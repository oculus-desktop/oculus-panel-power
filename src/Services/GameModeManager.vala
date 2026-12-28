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
    // Whether a game is running, and so whether Performance is to be held
    private bool wanted = false;
    private bool applying = false;
    // The daemon may go again before its proxy is there
    private uint generation = 0;

    private GameModeManager () {}

    construct {
        Bus.watch_name (
            BusType.SESSION, DBusInterfaces.GAMEMODE_NAME, BusNameWatcherFlags.NONE,
            on_gamemode_appeared, on_gamemode_vanished
        );
    }

    private void on_gamemode_appeared (DBusConnection connection, string name, string owner) {
        connect_to_gamemode.begin (connection, name);
    }

    private async void connect_to_gamemode (DBusConnection connection, string name) {
        var current = ++generation;
        try {
            DBusInterfaces.GameModeDaemon proxy = yield connection.get_proxy (
                name, DBusInterfaces.GAMEMODE_PATH, DBusProxyFlags.NONE
            );
            if (current != generation) {
                return;
            }

            gamemode = proxy;
            gamemode.g_properties_changed.connect (update);
            update ();
        } catch (Error e) {
            warning ("Could not connect to GameMode: %s", e.message);
        }
    }

    private void on_gamemode_vanished (DBusConnection connection, string name) {
        generation++;
        gamemode = null;
        update ();
    }

    private void update () {
        var count = gamemode == null ? null : gamemode.get_cached_property ("ClientCount");
        var value = count != null && count.get_int32 () > 0;
        if (value == wanted) {
            return;
        }

        wanted = value;
        if (!applying) {
            apply.begin ();
        }
    }

    /* Takes or lets go of the hold until it is as wanted, which may change while a call is on its way */
    private async void apply () {
        applying = true;
        var value = wanted;
        do {
            value = wanted;
            if (value && !has_hold) {
                yield hold ();
            } else if (!value && has_hold) {
                try {
                    yield hold_proxy.release_profile (cookie);
                } catch (Error e) {
                    warning ("Could not release performance profile: %s", e.message);
                }
                has_hold = false;
            }
        } while (value != wanted);

        applying = false;
        active = value;
    }

    private async void hold () {
        try {
            if (hold_proxy == null) {
                hold_proxy = yield Bus.get_proxy (
                    BusType.SYSTEM,
                    DBusInterfaces.POWER_PROFILES_DAEMON_NAME,
                    DBusInterfaces.POWER_PROFILES_DAEMON_PATH,
                    DBusProxyFlags.NONE
                );
            }
            cookie = yield hold_proxy.hold_profile (
                "performance", "Game Mode is active", "com.oculusdesktop.wingpanel.power"
            );
            has_hold = true;
        } catch (Error e) {
            // Hardware without a performance profile (VMs, some laptops) is expected: not a warning.
            if (e is DBusError.INVALID_ARGS) {
                debug ("Performance profile unavailable: %s", e.message);
            } else {
                warning ("Could not hold performance profile: %s", e.message);
            }
        }
    }
}
