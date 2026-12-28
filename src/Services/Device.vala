/*
 * Copyright (c) 2011-2015 elementary LLC. (https://elementary.io)
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, write to the
 * Free Software Foundation, Inc., 51 Franklin Street - Fifth Floor,
 * Boston, MA 02110-1301, USA.
 */

public class Power.Services.Device : Object {
    private const string DEVICE_INTERFACE = "org.freedesktop.UPower";

    [CCode (type_signature = "u")]
    public enum State {
        UNKNOWN = 0,
        CHARGING = 1,
        DISCHARGING = 2,
        EMPTY = 3,
        FULLY_CHARGED = 4,
        PENDING_CHARGE = 5,
        PENDING_DISCHARGE = 6
    }

    [CCode (type_signature = "u")]
    public enum Technology {
        UNKNOWN = 0,
        LITHIUM_ION = 1,
        LITHIUM_POLYMER = 2,
        LITHIUM_IRON_PHOSPHATE = 3,
        LEAD_ACID = 4,
        NICKEL_CADMIUM = 5,
        NICKEL_METAL_HYDRIDE = 6
    }

    [CCode (type_signature = "u")]
    public enum Type {
        UNKNOWN = 0,
        LINE_POWER = 1,
        BATTERY = 2,
        UPS = 3,
        MONITOR = 4,
        MOUSE = 5,
        KEYBOARD = 6,
        PDA = 7,
        PHONE = 8,
        MEDIA_PLAYER = 9,
        TABLET = 10,
        COMPUTER = 11,
        GAMING_INPUT = 12,
        PEN = 13;
        public unowned string? get_name () {
            switch (this) {
                /* TODO: Do we want to differentiate between batteries and rechargeable batteries? (See German: Batterie <-> Akku) */
                case BATTERY:
                    return _("Battery");
                case UPS:
                    return _("UPS");
                case MONITOR:
                    return _("Display");
                case MOUSE:
                    return _("Mouse");
                case KEYBOARD:
                    return _("Keyboard");
                case PDA:
                    return _("PDA");
                case PHONE:
                    return _("Phone");
                case MEDIA_PLAYER:
                    return _("Media Player");
                case TABLET:
                    return _("Tablet");
                case COMPUTER:
                    return _("Computer");
                case GAMING_INPUT:
                    return _("Controller");
                case PEN:
                    return _("Pen");
                case LINE_POWER:
                    return _("Plugged In");
                default:
                    return null;
            }
        }

        public unowned string? get_icon_name () {
            switch (this) {
                case UPS:
                    return "uninterruptible-power-supply";
                case MOUSE:
                    return "input-mouse";
                case KEYBOARD:
                    return "input-keyboard";
                case PDA:
                case PHONE:
                    return "phone";
                case MEDIA_PLAYER:
                    return "multimedia-player";
                case TABLET:
                case PEN:
                    return "input-tablet";
                case GAMING_INPUT:
                    return "input-gaming";
                case COMPUTER:
                case MONITOR:
                case UNKNOWN:
                case BATTERY:
                case LINE_POWER:
                default:
                    return null;
            }
        }
    }

    private string device_path = "";

    private DBusInterfaces.Device? device = null;

    public bool coarse_battery_level { get; private set; default = false; }

    /* Battery health mode. The UPower display device doesn't mirror it, so DeviceManager sets it there. */
    public bool charge_threshold_enabled { get; set; default = false; }
    public bool has_history { get; private set; }
    public bool has_statistics { get; private set; }
    public bool is_present { get; private set; }
    public bool is_rechargeable { get; private set; }
    public bool online { get; private set; }
    public bool power_supply { get; private set; }
    public double capacity { get; private set; }
    public string description { get; private set; }
    public double energy { get; private set; }
    public double energy_empty { get; private set; }
    public double energy_full { get; private set; }
    public double energy_full_design { get; private set; }
    public double energy_rate { get; private set; }
    public double luminosity { get; private set; }
    public double percentage { get; private set; }
    public double temperature { get; private set; }
    public double voltage { get; private set; }
    public int64 time_to_empty { get; private set; }
    public int64 time_to_full { get; private set; }
    public string model { get; private set; }
    public string native_path { get; private set; }
    public string serial { get; private set; }
    public string vendor { get; private set; }
    public Power.Services.Device.State state { get; private set; }
    public Power.Services.Device.Technology technology { get; private set; }
    public Power.Services.Device.Type device_type { get; private set; }
    public uint64 update_time { get; private set; }

    // Extra property
    public bool is_charging { get; private set; }
    public bool is_a_battery { get; private set; }

    public signal void properties_updated ();

    public Device (string device_path) {
        this.device_path = device_path;
    }

    /* Reads the device from UPower; nothing about it is known until this returns true */
    public async bool load () {
        try {
            device = yield Bus.get_proxy (BusType.SYSTEM, DEVICE_INTERFACE, device_path, DBusProxyFlags.NONE);
        } catch (Error e) {
            critical ("Connecting to UPower device failed: %s", e.message);
            return false;
        }

        debug ("Connection to UPower device established");
        update_properties ();
        device.g_properties_changed.connect (update_properties);

        // DeviceManager sets this one on the display device
        notify["charge-threshold-enabled"].connect (update_description);
        return true;
    }

    /* A mouse or keyboard whose battery UPower does not know */
    public Device.accessory (OculusDevices.Device info) {
        device_path = "devices:" + info.id;
        update_accessory (info);
    }

    public void update_accessory (OculusDevices.Device info) {
        device_type = info.kind == "keyboard" ? Type.KEYBOARD : Type.MOUSE;
        model = info.name;
        vendor = "";
        native_path = "";
        serial = "";
        is_present = true;
        coarse_battery_level = info.battery_coarse;
        percentage = int.max (info.battery_percentage, 0);
        state = info.battery_state == "charging" ? State.CHARGING
                : info.battery_state == "full" ? State.FULLY_CHARGED
                : info.battery_percentage < 0 ? State.UNKNOWN : State.DISCHARGING;
        is_charging = state == State.CHARGING || state == State.FULLY_CHARGED;
        is_a_battery = true;
        description = info.battery_description ();
        properties_updated ();
    }

    private bool flag (string name) {
        var value = device.get_cached_property (name);
        return value != null && value.get_boolean ();
    }

    private double number (string name) {
        var value = device.get_cached_property (name);
        return value == null ? 0 : value.get_double ();
    }

    private uint32 code (string name) {
        var value = device.get_cached_property (name);
        return value == null ? 0 : value.get_uint32 ();
    }

    private int64 seconds (string name) {
        var value = device.get_cached_property (name);
        return value == null ? 0 : value.get_int64 ();
    }

    private string text (string name) {
        var value = device.get_cached_property (name);
        return value == null ? "" : value.get_string ();
    }

    private void update_properties () {
        coarse_battery_level = code ("BatteryLevel") != 1;
        has_history = flag ("HasHistory");
        has_statistics = flag ("HasStatistics");
        is_present = flag ("IsPresent");
        is_rechargeable = flag ("IsRechargeable");
        online = flag ("Online");
        power_supply = flag ("PowerSupply");
        capacity = number ("Capacity");
        energy = number ("Energy");
        energy_empty = number ("EnergyEmpty");
        energy_full = number ("EnergyFull");
        energy_full_design = number ("EnergyFullDesign");
        energy_rate = number ("EnergyRate");
        luminosity = number ("Luminosity");
        percentage = number ("Percentage");
        temperature = number ("Temperature");
        voltage = number ("Voltage");
        time_to_empty = seconds ("TimeToEmpty");
        time_to_full = seconds ("TimeToFull");
        model = text ("Model");
        native_path = text ("NativePath");
        serial = text ("Serial");
        vendor = text ("Vendor");
        device_type = determine_device_type ();
        state = (Power.Services.Device.State) code ("State");
        technology = (Power.Services.Device.Technology) code ("Technology");
        var updated = device.get_cached_property ("UpdateTime");
        update_time = updated == null ? 0 : updated.get_uint64 ();

        if (!device_path.has_suffix ("/DisplayDevice")) {
            charge_threshold_enabled = flag ("ChargeThresholdEnabled");
        }

        is_charging = state == Power.Services.Device.State.FULLY_CHARGED || state == Power.Services.Device.State.CHARGING;
        is_a_battery = device_type != Power.Services.Device.Type.UNKNOWN && device_type != Power.Services.Device.Type.LINE_POWER;

        update_description ();
        properties_updated ();
    }

    private Power.Services.Device.Type determine_device_type () {
        var type = (Power.Services.Device.Type) code ("Type");
        // In case a all-in-one keyboard is clasified as mouse because of a mouse pointer. we should show it as keyboard.
        // referenced upstream issue https://gitlab.freedesktop.org/upower/upower/-/issues/139
        if (type == Type.MOUSE && model.contains ("keyboard")) {
            return Type.KEYBOARD;
        }
        return type;
    }

    public string get_symbolic_icon_name_for_battery () {
        if (!is_a_battery) {
            return "panel-power-symbolic";
        }

        var icon_name = "battery";

        if (percentage > 10) {
            // Round to the nearest 5 percent
            // Clamp to 20. There is no 15. Make sure we don't have single px red line until < 10
            int rounded_percentage = (int) (5 * Math.round (percentage / 5)).clamp (20, 100);
            icon_name += "-%i".printf (rounded_percentage);
        } else if (percentage > 0) {
            icon_name += "-10";
        } else {
            icon_name += "-0";
        }

        if (is_charging) {
            icon_name += "-charging";
        } else if (percentage == 0) {
            icon_name = "battery-0";
        } else if (time_to_empty >= 0 && time_to_empty < 15 * 60 && percentage > 0) {
            // Prevent showing battery-0-symbolic if there's still battery left
            int rounded_percentage = (int) (5 * Math.round (percentage / 5)).clamp (20, 100);
            icon_name = "battery-%i".printf (rounded_percentage);
        }

        return icon_name += "-symbolic";
    }

    public string get_icon_name_for_battery () {
        if (!is_a_battery) {
            return "panel-power-symbolic";
        }
        if (percentage == 100 && is_charging) {
            return "battery-full-charged";
        }
        unowned string battery_icon = get_battery_icon ();
        if (is_charging) {
            return battery_icon + "-charging";
        } else {
            return battery_icon;
        }
    }

    private unowned string get_battery_icon () {
        if (coarse_battery_level) {
            if (percentage < 20) {
                return "battery-empty";
            } else if (percentage < 40) {
                return "battery-caution";
            } else if (percentage < 60) {
                return "battery-low";
            } else if (percentage < 80) {
                return "battery-good";
            } else {
                return "battery-full";
            }
        }

        if (percentage <= 0) {
            return "battery-good";
        }

        if (percentage < 10 && (time_to_empty == 0 || time_to_empty < 30 * 60)) {
            return "battery-empty";
        }

        if (percentage < 37.5f) {
            return "battery-caution";
        }

        if (percentage < 62.5f) {
            return "battery-low";
        }

        if (percentage < 87.5f) {
            return "battery-good";
        }

        return "battery-full";
    }

    private void update_description () {
        if (!is_a_battery) {
            return;
        }

        if (percentage == 0 && state == UNKNOWN) {
            description = _("Unknown. Device may be locked.");
            return;
        }

        if (coarse_battery_level) {
            // Coarse battery level can sometimes be unknown, percentage is more reliable
            if (percentage < 20) {
                description = C_("battery-level", "Critical");
            } else if (percentage < 40) {
                description = C_("battery-level", "Low");
            } else if (percentage < 60) {
                description = C_("battery-level", "Good");
            } else if (percentage < 80) {
                description = C_("battery-level", "High");
            } else {
                description = C_("battery-level", "Full");
            }
        } else {
            // Plugged in but not charging because battery health mode holds the charge back: say so
            // instead of "remaining", which reads as if the charger isn't connected
            if (charge_threshold_enabled && percentage < 100
                && (state == Power.Services.Device.State.PENDING_CHARGE
                    || state == Power.Services.Device.State.FULLY_CHARGED)) {
                description = _("%.0f%%—Charging paused by battery health mode").printf (percentage);
                return;
            }

            if (state == Power.Services.Device.State.PENDING_CHARGE) {
                description = _("%.0f%%—Not charging").printf (percentage);
                return;
            }

            if (is_charging) {
                if (percentage == 100) {
                    description = _("Fully charged");
                    return;
                }

                // Also when there is no time estimate, for example when charging has stopped just short of 100%
                description = _("%.0f%% charged").printf (percentage);
            } else {
                description = _("%.0f%% remaining").printf (percentage);
            }
        }

        if (is_charging && time_to_full > 0) {
            description += "—";
            if (time_to_full >= 3600) {
                var hours = time_to_full / 3600;
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld hour until full",
                    "%lld hours until full",
                    (ulong) hours
                ).printf (hours);
            } else if (time_to_full >= 60) {
                var minutes = time_to_full / 60;
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld minute until full",
                    "%lld minutes until full",
                    (ulong) minutes
                ).printf (minutes);
            } else {
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld second until full",
                    "%lld seconds until full",
                    (ulong) time_to_full
                ).printf (time_to_full);
            }
        } else if (time_to_empty > 0) {
            description += "—";
            if (time_to_empty >= 3600) {
                var hours = time_to_empty / 3600;
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld hour until empty",
                    "%lld hours until empty",
                    (ulong) hours
                ).printf (hours);
            } else if (time_to_empty >= 60) {
                var minutes = time_to_empty / 60;
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld minute until empty",
                    "%lld minutes until empty",
                    (ulong) minutes
                ).printf (minutes);
            } else {
                description += dngettext (
                    Constants.GETTEXT_PACKAGE,
                    "%lld second until empty",
                    "%lld seconds until empty",
                    (ulong) time_to_empty
                ).printf (time_to_empty);
            }
        }
    }
}
