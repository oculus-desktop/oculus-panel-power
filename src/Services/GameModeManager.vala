/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * Oculus Desktop downstream patch (oculus/gamemode): not for elementary upstream.
 * Removal condition: elementary gains GameMode integration in panel-power.
 */

/**
 * Holds the "performance" power profile while gamemoded has at least one client.
 * Uses HoldProfile, so the user's configured profile is never modified and the
 * daemon restores it when the hold is released or this process dies.
 */
public class Power.Services.GameModeManager : Object {
    private static GameModeManager? instance;
    public static unowned GameModeManager get_default () {
        if (instance == null) {
            instance = new GameModeManager ();
        }
        return instance;
    }

    public bool active { get; private set; default = false; }

    private DBusInterfaces.GameModeDaemon? gamemode;
    private DBusInterfaces.PowerProfileHold? hold_proxy;
    private uint32 cookie = 0;
    private bool has_hold = false;

    private GameModeManager () {}

    construct {
        Bus.watch_name (
            BusType.SESSION, DBusInterfaces.GAMEMODE_NAME, BusNameWatcherFlags.NONE,
            on_gamemode_appeared, on_gamemode_vanished
        );
    }

    private void on_gamemode_appeared (DBusConnection connection, string name, string owner) {
        try {
            gamemode = connection.get_proxy_sync (
                name, DBusInterfaces.GAMEMODE_PATH, DBusProxyFlags.NONE
            );
            ((DBusProxy) gamemode).g_properties_changed.connect (update);
            update ();
        } catch (Error e) {
            warning ("Could not connect to GameMode: %s", e.message);
        }
    }

    private void on_gamemode_vanished (DBusConnection connection, string name) {
        gamemode = null;
        update ();
    }

    private void update () {
        apply_active (gamemode != null && gamemode.client_count > 0);
    }

    private void apply_active (bool value) {
        if (value == active) {
            return;
        }

        if (value) {
            try {
                if (hold_proxy == null) {
                    hold_proxy = Bus.get_proxy_sync (
                        BusType.SYSTEM,
                        DBusInterfaces.POWER_PROFILES_DAEMON_NAME,
                        DBusInterfaces.POWER_PROFILES_DAEMON_PATH,
                        DBusProxyFlags.NONE
                    );
                }
                cookie = hold_proxy.hold_profile ("performance", "Game Mode is active", "com.oculusdesktop.wingpanel.power");
                has_hold = true;
            } catch (Error e) {
                // Hardware without a performance profile (VMs, some laptops) is expected: not a warning.
                if (e is DBusError.INVALID_ARGS) {
                    debug ("Performance profile unavailable: %s", e.message);
                } else {
                    warning ("Could not hold performance profile: %s", e.message);
                }
            }
        } else if (has_hold) {
            try {
                hold_proxy.release_profile (cookie);
            } catch (Error e) {
                warning ("Could not release performance profile: %s", e.message);
            }
            has_hold = false;
        }

        active = value;
    }
}
