/*
 * Copyright 2026 elementary, Inc. (https://elementary.io)
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Authored by: Denis Garaev <garaevdi@outlook.com>
 */

/**
 * What Gala says about the screens, kept from its signals so that reading it never waits for Gala. Writes go one at a
 * time, and only the latest value of each is sent.
 */
public class Power.Services.BrightnessManager : Object {
    private const string GALA_INTERFACE = "com.oculusdesktop.gala.BrightnessManager";
    private const string GALA_PATH = "/com/oculusdesktop/gala/BrightnessManager";
    // Stands for all screens together in the queue of writes
    private const int GLOBAL = -1;
    private const double UNKNOWN = -1.0;

    /* The number of screens or their names are different */
    public signal void monitors_changed ();
    public signal void monitor_brightness_changed (int index, double value);

    private Power.GalaBrightnessManager? gala_brightness_manager;

    private static BrightnessManager? instance = null;

    public bool present { get; private set; default = false; }
    public bool has_monitors { get; private set; default = false; }

    private string[] names = {};
    private double[] values = {};
    private double global = UNKNOWN;
    // A later read supersedes one still on its way
    private uint generation = 0;

    private class Write {
        public int target;
        public double value;
    }

    private GenericArray<Write> writes = new GenericArray<Write> ();
    private bool writing = false;

    construct {
        connect_to_bus.begin ();
    }

    public static Power.Services.BrightnessManager get_default () {
        if (instance == null) {
            instance = new BrightnessManager ();
        }

        return instance;
    }

    private async void connect_to_bus () {
        try {
            gala_brightness_manager = yield Bus.get_proxy (BusType.SESSION, GALA_INTERFACE, GALA_PATH);
        } catch (Error e) {
            warning ("Couldn't connect to Gala's BrightnessManager: %s", e.message);
            return;
        }

        gala_brightness_manager.monitors_changed.connect (on_monitors_changed);
        gala_brightness_manager.monitor_brightness_changed.connect (on_monitor_brightness_changed);
        ((DBusProxy) gala_brightness_manager).notify["g-name-owner"].connect (on_monitors_changed);
        present = true;
        yield read ();
    }

    private async void read () {
        var current = ++generation;
        string[] new_names = {};
        double[] new_values = {};
        var new_global = UNKNOWN;

        if (((DBusProxy) gala_brightness_manager).g_name_owner != null) {
            var count = 0;
            try {
                count = yield gala_brightness_manager.get_n_monitors ();
            } catch (Error e) {
                warning ("Couldn't get number of monitors: %s", e.message);
            }

            for (int i = 0; i < count && current == generation; i++) {
                var name = "";
                var value = UNKNOWN;
                try {
                    name = yield gala_brightness_manager.get_monitor_name (i);
                } catch (Error e) {
                    warning ("Couldn't get %d monitor's name: %s", i, e.message);
                }

                try {
                    value = (yield gala_brightness_manager.get_monitor_brightness (i)).clamp (0.0001, 1);
                } catch (Error e) {
                    warning ("Couldn't get %d monitor's brightness: %s", i, e.message);
                }

                new_names += name;
                new_values += value;
            }

            if (count > 0 && current == generation) {
                try {
                    new_global = (yield gala_brightness_manager.get_global_brightness ()).clamp (0.0001, 1.0);
                } catch (Error e) {
                    warning ("Couldn't get global brightness: %s", e.message);
                }
            }
        }

        // What is still to be written is newer than what was read; it is all read again once written
        if (current != generation) {
            return;
        }

        var listed_differently = new_names.length != names.length;
        for (int i = 0; i < new_names.length && !listed_differently; i++) {
            listed_differently = new_names[i] != names[i];
        }

        int[] changed = {};
        for (int i = 0; i < new_values.length; i++) {
            if (writing && i < values.length) {
                new_values[i] = values[i];
            } else if (i >= values.length || new_values[i] != values[i]) {
                changed += i;
            }
        }

        names = new_names;
        values = new_values;
        // With no screens left there is no brightness, whatever was being written
        if (!writing || new_names.length == 0) {
            global = new_global;
        }

        has_monitors = names.length > 0;
        if (listed_differently) {
            monitors_changed ();
        }

        foreach (var i in changed) {
            monitor_brightness_changed (i, values[i]);
        }
    }

    public int get_n_monitors () {
        return names.length;
    }

    /* From 0.0001 to 1, or -1 when unknown */
    public double get_global_brightness () {
        return global;
    }

    public void set_global_brightness (double value) {
        if (!has_monitors) {
            return;
        }

        value = value.clamp (0.0001, 1.0);
        // As Gala does it: the screens keep their brightness relative to the brightest
        var brightest = 0.01;
        foreach (var monitor in values) {
            brightest = double.max (brightest, monitor);
        }

        global = value;
        for (int i = 0; i < values.length; i++) {
            if (values[i] != UNKNOWN) {
                values[i] = (double.max (values[i], 0.01) / brightest * value).clamp (0.0001, 1);
                monitor_brightness_changed (i, values[i]);
            }
        }

        write (GLOBAL, value);
    }

    public string get_monitor_name (int index) {
        return index >= 0 && index < names.length ? names[index] : "";
    }

    public double get_monitor_brightness (int index) {
        return index >= 0 && index < values.length ? values[index] : UNKNOWN;
    }

    public void set_monitor_brightness (int index, double value) {
        value = value.clamp (0.0001, 1);
        if (index >= 0 && index < values.length && values[index] != UNKNOWN) {
            values[index] = value;
            update_global ();
            monitor_brightness_changed (index, value);
        }

        write (index, value);
    }

    private void update_global () {
        var brightest = UNKNOWN;
        foreach (var monitor in values) {
            brightest = double.max (brightest, monitor);
        }

        global = brightest;
    }

    private void write (int target, double value) {
        if (gala_brightness_manager == null) {
            return;
        }

        for (int i = 0; i < writes.length; i++) {
            if (writes[i].target == target) {
                writes.remove_index (i);
                break;
            }
        }

        writes.add (new Write () { target = target, value = value });
        if (!writing) {
            send_writes.begin ();
        }
    }

    private async void send_writes () {
        writing = true;
        while (writes.length > 0) {
            var next = writes[0];
            writes.remove_index (0);
            try {
                if (next.target == GLOBAL) {
                    yield gala_brightness_manager.set_global_brightness (next.value);
                } else {
                    yield gala_brightness_manager.set_monitor_brightness (next.target, next.value);
                }
            } catch (Error e) {
                if (next.target == GLOBAL) {
                    warning ("Coulnd't set global brightness: %s", e.message);
                } else {
                    warning ("Coulnd't set %d monitor's brightness: %s", next.target, e.message);
                }
            }
        }

        writing = false;
        yield read ();
    }

    private void on_monitors_changed () {
        read.begin ();
    }

    private void on_monitor_brightness_changed (int index, double value) {
        // While writing, these are echoes of values already passed
        if (writing || index < 0 || index >= values.length) {
            return;
        }

        values[index] = value.clamp (0.0001, 1);
        update_global ();
        monitor_brightness_changed (index, values[index]);
    }
}
