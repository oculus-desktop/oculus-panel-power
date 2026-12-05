/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * Oculus Desktop downstream patch (oculus/gamemode): not for elementary upstream.
 */

namespace Power.Services.DBusInterfaces {
    public const string GAMEMODE_NAME = "com.feralinteractive.GameMode";
    public const string GAMEMODE_PATH = "/com/feralinteractive/GameMode";

    [DBus (name = "com.feralinteractive.GameMode")]
    interface GameModeDaemon : Object {
        public abstract int client_count { get; }
    }

    // HoldProfile/ReleaseProfile are part of net.hadess.PowerProfiles (also served by tuned-ppd).
    // The hold is released by the daemon when this process exits.
    [DBus (name = "net.hadess.PowerProfiles")]
    interface PowerProfileHold : Object {
        public abstract uint32 hold_profile (string profile, string reason, string application_id) throws Error;
        public abstract void release_profile (uint32 cookie) throws Error;
    }
}
