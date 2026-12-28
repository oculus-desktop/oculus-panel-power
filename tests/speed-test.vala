// Nothing the power indicator does waits for a service: the fakes answer slowly here, and the main loop keeps turning

private const int DELAY_MS = 300;

private delegate void Action ();

/* Runs `action` and keeps turning the loop, returning the longest it stood still */
private int64 stalled (uint ms, Action action) {
    var stall = new Speed.Stall ();
    settle (20);
    action ();
    return stall.finish (ms);
}

private void slow_services () {
    AtomicInt.set (ref Slow.ms, DELAY_MS);
}

private void quick_services () {
    AtomicInt.set (ref Slow.ms, 0);
}

// Waits out whatever the slow fakes are still busy with
private void speed_up (void* fixture) {
    quick_services ();
    settle (DELAY_MS * 2);
}

private void speed_down (void* fixture) {
    quick_services ();
    settle (DELAY_MS * 4);
}

private void a_popover_built_early_fills_in () {
    slow_services ();
    Power.Widgets.PopoverWidget? early = null;
    var gap = stalled (50, () => early = new Power.Widgets.PopoverWidget (true));
    assert_true (gap < Speed.Stall.LIMIT_MS);
    quick_services ();
    var manager = Power.Services.DeviceManager.get_default ();
    wait_for (() => manager.has_battery, "the battery");
    // "Show Percentage" appears once the battery is known
    var button = all (early, typeof (Granite.SwitchModelButton))[0];
    wait_for (() => ((Gtk.Revealer) button.get_parent ().get_parent ()).reveal_child, "Show Percentage");
    wait_for (() => all (early, typeof (Gtk.Scale)).length == 2, "the screens");
    wait_for (() => all (early, typeof (Gtk.CheckButton)).length >= 3, "the power modes");
}

private void reading_the_screens_does_not_wait () {
    slow_services ();
    Power.Services.BrightnessManager? manager = null;
    var gap = stalled (100, () => {
        manager = (Power.Services.BrightnessManager) Object.new (typeof (Power.Services.BrightnessManager));
        // What the tooltip reads
        if (manager.has_monitors) {
            manager.get_global_brightness ();
        }
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
    quick_services ();
    wait_for (() => manager.has_monitors, "the screens");
    wait_for (() => manager.get_global_brightness () == 0.5, "their brightness");

    // Once known, reading asks nothing
    settle ();
    var reads = AtomicInt.get (ref fakes.brightness.reads);
    for (var i = 0; i < 20; i++) {
        assert_true (manager.has_monitors);
        assert_true (manager.get_global_brightness () == 0.5);
        assert_true (manager.get_monitor_brightness (1) == 0.8);
        assert_cmpstr (manager.get_monitor_name (0), CompareOperator.EQ, "Screen 1");
    }
    assert_cmpint (AtomicInt.get (ref fakes.brightness.reads), CompareOperator.EQ, reads);
}

private void scrolling_the_brightness_does_not_wait () {
    var manager = Power.Services.BrightnessManager.get_default ();
    wait_for (() => manager.has_monitors && manager.get_global_brightness () == 0.5, "the screens");
    var writes = AtomicInt.get (ref fakes.brightness.writes);
    slow_services ();
    var gap = stalled (100, () => {
        // Ten steps of the scroll wheel
        for (var i = 1; i <= 10; i++) {
            manager.set_global_brightness (manager.get_global_brightness () + 0.01);
        }
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
    assert_true ((manager.get_global_brightness () - 0.6).abs () < 0.0001);
    wait_for (() => (fakes.brightness.get_global () - 0.6).abs () < 0.0001, "the last step");
    // The steps between are passed over while one is on its way
    settle (DELAY_MS * 3);
    assert_cmpint (AtomicInt.get (ref fakes.brightness.writes) - writes, CompareOperator.LE, 2);
}

private void reading_the_batteries_does_not_wait () {
    slow_services ();
    Power.Services.DeviceManager? manager = null;
    var gap = stalled (DELAY_MS * 2, () => {
        manager = (Power.Services.DeviceManager) Object.new (typeof (Power.Services.DeviceManager));
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
    quick_services ();
    wait_for (() => manager.has_battery && manager.display_device != null, "the battery");
}

private void device_signal (string name, string device) {
    try {
        fakes.connection.emit_signal (
            null, "/org/freedesktop/UPower", "org.freedesktop.UPower", name, new Variant ("(o)", DEVICES + device)
        );
    } catch (Error e) {
        error (e.message);
    }
}

private void a_device_gone_while_read_is_not_listed () {
    var manager = Power.Services.DeviceManager.get_default ();
    wait_for (() => manager.has_battery, "the battery");
    slow_services ();
    var gap = stalled (50, () => {
        device_signal ("DeviceAdded", "mouse");
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
    device_signal ("DeviceRemoved", "mouse");
    settle (DELAY_MS * 3);
    assert_false (manager.devices.has_key (DEVICES + "mouse"));
}

private int gets = 0;

private void a_missing_property_is_not_asked_for () {
    var manager = Power.Services.DeviceManager.get_default ();
    wait_for (() => manager.has_battery, "the battery");
    DBusConnection connection;
    try {
        connection = Bus.get_sync (BusType.SYSTEM);
    } catch (IOError e) {
        error (e.message);
    }
    var filter = connection.add_filter ((c, message, incoming) => {
        if (!incoming && message.get_member () == "Get") {
            AtomicInt.inc (ref gets);
        }
        return message;
    });
    device_signal ("DeviceAdded", "sparse");
    wait_for (() => manager.devices.has_key (DEVICES + "sparse"), "the older device");
    wait_for (() => manager.devices[DEVICES + "sparse"].percentage == 40, "its charge");
    settle ();
    connection.remove_filter (filter);
    assert_cmpint (AtomicInt.get (ref gets), CompareOperator.EQ, 0);
    device_signal ("DeviceRemoved", "sparse");
    wait_for (() => !manager.devices.has_key (DEVICES + "sparse"), "it to go");
}

private void watching_game_mode_does_not_wait () {
    slow_services ();
    Object? manager = null;
    var gap = stalled (DELAY_MS * 2, () => {
        manager = Object.new (typeof (Power.Services.GameModeManager));
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
}

private void game_count (int count) {
    fakes.game_mode.client_count = count;
    fakes.changed (
        "/com/feralinteractive/GameMode", "com.feralinteractive.GameMode", "ClientCount", new Variant.int32 (count)
    );
}

private void holding_performance_does_not_wait () {
    var manager = Power.Services.GameModeManager.get_default ();
    wait_for (() => !manager.active, "no game");
    settle ();
    fakes.profiles.forget ();
    var gap = stalled (50, () => {
        slow_services ();
        game_count (1);
    });
    assert_true (gap < Speed.Stall.LIMIT_MS);
    // The game ends while the hold is still on its way: it is let go once taken
    game_count (0);
    wait_for (() => fakes.profiles.calls () == "hold performance;release 7", "the hold to be let go");
    assert_false (manager.active);
}

private void listing_power_modes_does_not_wait () {
    slow_services ();
    Power.Widgets.PowerModeList? list = null;
    var gap = stalled (DELAY_MS * 2, () => list = new Power.Widgets.PowerModeList ());
    assert_true (gap < Speed.Stall.LIMIT_MS);
    quick_services ();
    wait_for (() => all (list, typeof (Gtk.CheckButton)).length == 3, "the modes");
}

private void a_removed_device_row_is_freed () {
    var manager = Power.Services.DeviceManager.get_default ();
    wait_for (() => manager.has_battery, "the battery");
    var row = new Power.Widgets.DeviceRow (manager.devices[DEVICES + "battery"]);
    var weak_row = WeakRef (row);
    row = null;
    assert_null (weak_row.get ());
}

private void screen_rows_are_kept_and_freed () {
    var list = new Power.Widgets.ScreenBrightnessList ();
    wait_for (() => all (list, typeof (Power.Widgets.ScreenBrightnessRow)).length == 2, "the screens");
    var first = all (list, typeof (Power.Widgets.ScreenBrightnessRow))[0];

    var manager = Power.Services.BrightnessManager.get_default ();
    fakes.brightness.set_count (3);
    wait_for (() => all (list, typeof (Power.Widgets.ScreenBrightnessRow)).length == 3, "a third screen");
    assert_true (all (list, typeof (Power.Widgets.ScreenBrightnessRow))[0] == first);

    var last = WeakRef (all (list, typeof (Power.Widgets.ScreenBrightnessRow))[2]);
    fakes.brightness.set_count (1);
    wait_for (() => manager.get_n_monitors () == 1, "one screen");
    settle ();
    assert_null (last.get ());
}

// A scroll step reads two settings: they are made once, not at every step
private void scrolling_makes_its_settings_once () {
    assert_true (Power.Utils.mouse_settings () == Power.Utils.mouse_settings ());
    assert_true (Power.Utils.touchpad_settings () == Power.Utils.touchpad_settings ());
}

private void gala_name (string method, Variant arguments) {
    try {
        fakes.connection.call_sync (
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", method, arguments, null,
            DBusCallFlags.NONE, -1
        );
    } catch (Error e) {
        error (e.message);
    }
}

// Read once and kept, so a Gala that restarts or comes late has to be read when it arrives
private void a_restarted_gala_is_read_again () {
    var manager = Power.Services.BrightnessManager.get_default ();
    wait_for (() => manager.has_monitors, "the screens");
    gala_name ("ReleaseName", new Variant ("(s)", "com.oculusdesktop.gala.BrightnessManager"));
    wait_for (() => !manager.has_monitors, "no screens without Gala");
    gala_name ("RequestName", new Variant ("(su)", "com.oculusdesktop.gala.BrightnessManager", 0));
    wait_for (() => manager.has_monitors && manager.get_global_brightness () > 0, "the screens again");
}

private void a_gala_gone_mid_write_leaves_no_brightness () {
    var manager = Power.Services.BrightnessManager.get_default ();
    wait_for (() => manager.has_monitors && manager.get_global_brightness () > 0, "the screens");
    slow_services ();
    manager.set_global_brightness (0.7);
    gala_name ("ReleaseName", new Variant ("(s)", "com.oculusdesktop.gala.BrightnessManager"));
    wait_for (() => !manager.has_monitors, "no screens without Gala");
    var level = manager.get_global_brightness ();
    quick_services ();
    settle (DELAY_MS * 2);
    gala_name ("RequestName", new Variant ("(su)", "com.oculusdesktop.gala.BrightnessManager", 0));
    wait_for (() => manager.has_monitors && manager.get_global_brightness () > 0, "the screens again");
    assert_true (level == -1.0);
}

private void the_power_mode_list_is_freed () {
    var list = new Power.Widgets.PowerModeList ();
    wait_for (() => all (list, typeof (Gtk.CheckButton)).length == 3, "the modes");
    var weak_list = WeakRef (list);
    list = null;
    settle ();
    assert_null (weak_list.get ());
}

// Run before anything has made the indicator's managers
public void add_early_tests (TestSuite suite) {
    suite.add (new TestCase ("early-popover", () => {}, () => a_popover_built_early_fills_in (), speed_down));
}

public void add_speed_tests (TestSuite suite) {
    suite.add (new TestCase (
        "speed-screens", speed_up, (fixture) => reading_the_screens_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "speed-scroll", speed_up, (fixture) => scrolling_the_brightness_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "speed-batteries", speed_up, (fixture) => reading_the_batteries_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "speed-device-gone", speed_up, (fixture) => a_device_gone_while_read_is_not_listed (), speed_down
    ));
    suite.add (new TestCase (
        "speed-missing-property", speed_up, (fixture) => a_missing_property_is_not_asked_for (), speed_down
    ));
    suite.add (new TestCase (
        "speed-game-mode-watch", speed_up, (fixture) => watching_game_mode_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "speed-game-mode-hold", speed_up, (fixture) => holding_performance_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "speed-modes", speed_up, (fixture) => listing_power_modes_does_not_wait (), speed_down
    ));
    suite.add (new TestCase (
        "leak-device-row", speed_up, (fixture) => a_removed_device_row_is_freed (), speed_down
    ));
    suite.add (new TestCase (
        "leak-screen-rows", speed_up, (fixture) => screen_rows_are_kept_and_freed (), speed_down
    ));
    suite.add (new TestCase (
        "scroll-settings", speed_up, (fixture) => scrolling_makes_its_settings_once (), speed_down
    ));
    suite.add (new TestCase (
        "gala-restarted", speed_up, (fixture) => a_restarted_gala_is_read_again (), speed_down
    ));
    suite.add (new TestCase (
        "leak-mode-list", speed_up, (fixture) => the_power_mode_list_is_freed (), speed_down
    ));
    suite.add (new TestCase (
        "gala-gone-mid-write", speed_up, (fixture) => a_gala_gone_mid_write_leaves_no_brightness (), speed_down
    ));
}
