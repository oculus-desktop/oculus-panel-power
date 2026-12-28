/*
 * Copyright (c) 2011-2021 elementary LLC. (https://elementary.io)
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

public class Power.Services.DeviceManager : Object {
    private const string UPOWER_INTERFACE = "org.freedesktop.UPower";
    private const string UPOWER_PATH = "/org/freedesktop/UPower";
    private static DeviceManager? instance = null;

    private DBusInterfaces.UPower? upower = null;

    public Gee.HashMap<string, Device> devices { get; private set; }
    public Gee.Iterator batteries { get; private set; }
    public Device display_device { get; private set; }
    public bool has_battery { get; private set; }
    public bool on_battery { get; private set; }
    public bool on_low_battery { get; private set; }

    // Devices being read, so that one is not read twice and one that goes in the meantime is not listed
    private HashTable<string, Device> loading = new HashTable<string, Device> (str_hash, str_equal);

    public signal void battery_registered (string device_path, Device battery);
    public signal void battery_deregistered (string device_path);

    construct {
        connect_to_bus.begin ((obj, res) => {
            if (connect_to_bus.end (res)) {
                update_properties ();
                update_batteries ();
                connect_signals ();
                read_devices.begin ();
            }

            OculusDevices.Client.get_default ().changed.connect (update_accessories);
            update_accessories ();
        });
    }

    /* Batteries of mice and keyboards that only the device service can read, listed along with UPower's */
    private void update_accessories () {
        var found = new Gee.HashMap<string, OculusDevices.Device> ();
        foreach (unowned var info in OculusDevices.Client.get_default ().battery_devices ()) {
            found["devices:" + info.id] = info;
        }

        var gone = new Gee.ArrayList<string> ();
        foreach (var path in devices.keys) {
            if (path.has_prefix ("devices:") && !found.has_key (path)) {
                gone.add (path);
            }
        }

        foreach (var path in gone) {
            devices.unset (path);
            update_batteries ();
            battery_deregistered (path);
        }

        foreach (var entry in found.entries) {
            if (devices.has_key (entry.key)) {
                devices[entry.key].update_accessory (entry.value);
            } else {
                var device = new Device.accessory (entry.value);
                devices[entry.key] = device;
                update_batteries ();
                battery_registered (entry.key, device);
            }
        }
    }

    // singleton one class object in memory. use instance to get data.
    public static unowned DeviceManager get_default () {
        if (instance == null) {
            instance = new DeviceManager ();
        }

        return instance;
    }

    private async bool connect_to_bus () {
        devices = new Gee.HashMap<string, Device> ();

        try {
            upower = yield Bus.get_proxy (
                BusType.SYSTEM,
                UPOWER_INTERFACE,
                UPOWER_PATH,
                DBusProxyFlags.NONE
            );
            debug ("Connection to UPower bus established");

            return true;
        } catch (Error e) {
            critical ("Connecting to UPower bus failed: %s", e.message);

            return false;
        }
    }

    private async void read_devices () {
        if (upower == null) {
            return;
        }

        try {
            // Add Display Device for Panel display
            var display = new Device (yield upower.get_display_device ());
            yield display.load ();
            display_device = display;
            update_charge_limit ();

            // Fetch other devices for Detail in Panel
            foreach (ObjectPath device_path in yield upower.enumerate_devices ()) {
                yield register_device (device_path, true);
            }
        } catch (Error e) {
            critical ("Reading UPower devices failed: %s", e.message);
        }
    }

    private void connect_signals () requires (upower != null) {
        upower.g_properties_changed.connect (() => {
            update_properties ();
            update_batteries ();
        });

        upower.DeviceAdded.connect (on_device_added);
        upower.DeviceRemoved.connect (deregister_device);
    }

    private void on_device_added (ObjectPath device_path) {
        register_device.begin (device_path, false);
    }

    private void update_properties () requires (upower != null) {
        var value = upower.get_cached_property ("OnBattery");
        on_battery = value != null && value.get_boolean ();
    }

    private void update_batteries () {
        batteries = devices.filter ((entry) => {
            var device = entry.value;
            return device.is_a_battery;
        });

        has_battery = batteries.has_next ();
    }

    // The display device stands in for the batteries in the panel, so it follows their battery health mode
    private void update_charge_limit () {
        if (display_device == null) {
            return;
        }

        bool enabled = false;
        foreach (var device in devices.values) {
            if (device.is_a_battery && device.power_supply && device.charge_threshold_enabled) {
                enabled = true;
                break;
            }
        }

        display_device.charge_threshold_enabled = enabled;
    }

    private async void register_device (ObjectPath device_path, bool skip_empty) {
        if (devices.has_key (device_path) || loading.contains (device_path)) {
            return;
        }

        var device = new Device (device_path);
        loading[device_path] = device;
        yield device.load ();
        if (loading[device_path] != device) {
            return;
        }

        loading.remove (device_path);

        // this prevents from showing weird devices to show up.
        // such as a laptops track pad pointer to show up as wacom tablet with no battery.
        if (skip_empty && device.technology == Device.Technology.UNKNOWN && device.state == Device.State.UNKNOWN) {
            return;
        }

        devices.@set (device_path, device);
        debug ("Device \"%s\" registered", device_path);
        update_batteries ();

        device.notify["charge-threshold-enabled"].connect (update_charge_limit);
        update_charge_limit ();

        if (device.is_a_battery) {
            battery_registered (device_path, device);
        }
    }

    private void deregister_device (ObjectPath device_path) {
        loading.remove (device_path);
        if (!devices.has_key (device_path)) {
            return;
        }

        var device = devices.@get (device_path);

        if (!devices.unset (device_path)) {
            return;
        }

        debug ("Device \"%s\" deregistered", device_path);
        update_batteries ();
        update_charge_limit ();

        if (device.is_a_battery) {
            battery_deregistered (device_path);
        }
    }
}
