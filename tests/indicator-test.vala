// Runs the power indicator against fake UPower, Gala, GameMode and power profile services on a private bus

// How long the fakes take to answer, to show that nothing waits for them
public class Slow {
    public static int ms = 0;

    public static void pause () {
        Thread.usleep (AtomicInt.get (ref ms) * 1000);
    }
}

// Older UPower has fewer properties
[DBus (name = "org.freedesktop.UPower.Device")]
public class FakeSparseDevice : Object {
    public double percentage { get; set; default = 40; }
    public uint32 state { get; set; default = 2; }
    public uint32 technology { get; set; default = 1; }
    [DBus (name = "Type")]
    public uint32 kind { get; set; default = 2; }
}

[DBus (name = "org.freedesktop.UPower")]
public class FakeUPower : Object {
    public bool on_battery { get; set; default = true; }
    private ObjectPath[] paths = {};

    public signal void device_added (ObjectPath device_path);
    public signal void device_removed (ObjectPath device_path);

    [DBus (visible = false)]
    public void list (string[] devices) {
        paths = {};
        foreach (unowned var path in devices) {
            paths += new ObjectPath (path);
        }
    }

    public ObjectPath[] enumerate_devices () throws Error {
        Slow.pause ();
        return paths;
    }

    public ObjectPath get_display_device () throws Error {
        Slow.pause ();
        return new ObjectPath ("/org/freedesktop/UPower/devices/DisplayDevice");
    }
}

[DBus (name = "org.freedesktop.UPower.Device")]
public class FakeDevice : Object {
    public bool charge_threshold_enabled { get; set; }
    public bool has_history { get; set; }
    public bool has_statistics { get; set; }
    public bool is_present { get; set; default = true; }
    public bool is_rechargeable { get; set; default = true; }
    public bool online { get; set; }
    public bool power_supply { get; set; default = true; }
    public double capacity { get; set; default = 90; }
    public double energy { get; set; }
    public double energy_empty { get; set; }
    public double energy_full { get; set; }
    public double energy_full_design { get; set; }
    public double energy_rate { get; set; }
    public double luminosity { get; set; }
    private double _percentage;
    public double percentage {
        get {
            Slow.pause ();
            return _percentage;
        }
        set {
            _percentage = value;
        }
    }
    public double temperature { get; set; }
    public double voltage { get; set; }
    public int64 time_to_empty { get; set; }
    public int64 time_to_full { get; set; }
    public string model { get; set; default = ""; }
    public string native_path { get; set; default = ""; }
    public string serial { get; set; default = ""; }
    public string vendor { get; set; default = ""; }
    public uint32 battery_level { get; set; default = 1; }
    public uint32 state { get; set; default = 2; }
    public uint32 technology { get; set; default = 1; }
    [DBus (name = "Type")]
    public uint32 kind { get; set; default = 2; }
    public uint64 update_time { get; set; }
}

[DBus (name = "com.oculusdesktop.gala.BrightnessManager")]
public class FakeBrightness : Object {
    private double global = 0.5;
    private double[] monitors = { 0.4, 0.8 };

    // Makes the calls about a single monitor fail
    [DBus (visible = false)]
    public bool fail { get; set; }
    // Makes the overall brightness unreadable, with the screens still listed
    [DBus (visible = false)]
    public bool fail_global { get; set; }

    public signal void monitors_changed ();
    public signal void monitor_brightness_changed (int index, double value);

    [DBus (visible = false)]
    public int reads;
    [DBus (visible = false)]
    public int writes;

    [DBus (visible = false)]
    public void reset () {
        fail = false;
        fail_global = false;
        global = 0.5;
        monitors = { 0.4, 0.8 };
        monitors_changed ();
    }

    [DBus (visible = false)]
    public void set_count (int count) {
        double[] values = {};
        for (var i = 0; i < count; i++) {
            values += 0.5;
        }
        monitors = values;
        monitors_changed ();
    }

    [DBus (visible = false)]
    public double get_global () {
        return global;
    }

    [DBus (visible = false)]
    public double value_of (int index) {
        return monitors[index];
    }

    private void check () throws Error {
        if (fail) {
            throw new IOError.FAILED ("No such monitor");
        }
    }

    public double get_global_brightness () throws Error {
        Slow.pause ();
        AtomicInt.inc (ref reads);
        if (fail_global) {
            throw new IOError.FAILED ("No overall brightness");
        }
        return global;
    }

    public void set_global_brightness (double scale) throws Error {
        Slow.pause ();
        AtomicInt.inc (ref writes);
        global = scale;
    }

    public int get_n_monitors () throws Error {
        Slow.pause ();
        AtomicInt.inc (ref reads);
        return monitors.length;
    }

    public string get_monitor_name (int index) throws Error {
        Slow.pause ();
        AtomicInt.inc (ref reads);
        check ();
        return "Screen %d".printf (index + 1);
    }

    public double get_monitor_brightness (int index) throws Error {
        Slow.pause ();
        AtomicInt.inc (ref reads);
        check ();
        return monitors[index];
    }

    public void set_monitor_brightness (int index, double brightness) throws Error {
        Slow.pause ();
        AtomicInt.inc (ref writes);
        check ();
        monitors[index] = brightness;
    }
}

// Grabs the brightness keys, and shows what the indicator asks it to
[DBus (name = "org.gnome.Shell")]
public class FakeShell : Object {
    public signal void accelerator_activated (uint action, HashTable<string, Variant> parameters);

    private HashTable<string, uint> grabs = new HashTable<string, uint> (str_hash, str_equal);
    private uint last = 0;
    private double[] shown = {};

    public uint grab_accelerator (string accelerator, uint mode, uint flags) throws Error {
        lock (grabs) {
            grabs[accelerator] = ++last;
            return last;
        }
    }

    public bool ungrab_accelerators (uint[] actions) throws Error {
        return true;
    }

    [DBus (name = "ShowOSD")]
    public void show_osd (HashTable<string, Variant> parameters) throws Error {
        lock (grabs) {
            shown += parameters["level"].get_double ();
        }
    }

    // As the key pressed: the latest to grab it hears of it
    [DBus (visible = false)]
    public void press (string accelerator) {
        uint action;
        lock (grabs) {
            action = grabs[accelerator];
        }
        accelerator_activated (action, new HashTable<string, Variant> (str_hash, str_equal));
    }

    [DBus (visible = false)]
    public uint grabbed () {
        lock (grabs) {
            return last;
        }
    }

    [DBus (visible = false)]
    public double[] levels () {
        lock (grabs) {
            return shown;
        }
    }
}

[DBus (name = "com.feralinteractive.GameMode")]
public class FakeGameMode : Object {
    private int _count;
    public int client_count {
        get {
            Slow.pause ();
            return _count;
        }
        set {
            _count = value;
        }
    }
}

[DBus (name = "net.hadess.PowerProfiles")]
public class FakeProfiles : Object {
    private string[] made = {};

    public string active_profile { owned get; set; default = "balanced"; }

    public HashTable<string, Variant>[] profiles {
        owned get {
            Slow.pause ();
            HashTable<string, Variant>[] result = {};
            foreach (unowned var name in new string[] { "power-saver", "balanced", "performance" }) {
                var profile = new HashTable<string, Variant> (str_hash, str_equal);
                profile["Profile"] = name;
                result += profile;
            }
            return result;
        }
    }

    [DBus (visible = false)]
    public void forget () {
        lock (made) {
            made = {};
        }
    }

    [DBus (visible = false)]
    public string calls () {
        lock (made) {
            return string.joinv (";", made);
        }
    }

    public uint32 hold_profile (string profile, string reason, string application_id) throws Error {
        Slow.pause ();
        lock (made) {
            made += "hold " + profile;
        }
        return 7;
    }

    public void release_profile (uint32 cookie) throws Error {
        Slow.pause ();
        lock (made) {
            made += "release %u".printf (cookie);
        }
    }
}

// Granite asks the portal for the colour scheme
[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    public Variant read (string namespace, string key) throws Error {
        return new Variant.variant (value_of (key));
    }

    public Variant read_one (string namespace, string key) throws Error {
        return value_of (key);
    }

    public HashTable<string, HashTable<string, Variant>> read_all (string[] namespaces) throws Error {
        return new HashTable<string, HashTable<string, Variant>> (str_hash, str_equal);
    }

    private static Variant value_of (string key) {
        return key == "accent-color" ? new Variant ("(ddd)", 0.2, 0.4, 0.6) : new Variant.uint32 (0);
    }
}

public const string DEVICES = "/org/freedesktop/UPower/devices/";

public class Fakes {
    public FakeUPower upower = new FakeUPower ();
    public FakeDevice display = new FakeDevice ();
    public FakeDevice battery = new FakeDevice ();
    public FakeDevice mouse = new FakeDevice ();
    public FakeSparseDevice sparse = new FakeSparseDevice ();
    public FakeBrightness brightness = new FakeBrightness ();
    public FakeGameMode game_mode = new FakeGameMode ();
    public FakeShell shell = new FakeShell ();
    public FakeProfiles profiles = new FakeProfiles ();
    public DBusConnection connection;

    private string address;
    private MainContext context = new MainContext ();
    private AsyncQueue<bool> ready = new AsyncQueue<bool> ();

    public Fakes (string address) {
        this.address = address;
        set_battery ();
        mouse.kind = 5;
        mouse.percentage = 30;
        mouse.model = "Mouse";
        mouse.power_supply = false;
        upower.list ({ DEVICES + "battery" });
        new Thread<void> ("fakes", serve);
        ready.pop ();
    }

    // As the computer's battery starts out: on battery, a little over half full
    public void set_battery () {
        display.state = battery.state = 2;
        display.percentage = battery.percentage = 55;
        display.time_to_empty = battery.time_to_empty = 2 * 3600;
        display.time_to_full = battery.time_to_full = 0;
    }

    private void serve () {
        context.push_thread_default ();
        try {
            connection = new DBusConnection.for_address_sync (
                address, DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION
            );
            connection.register_object ("/org/freedesktop/UPower", upower);
            connection.register_object (DEVICES + "DisplayDevice", display);
            connection.register_object (DEVICES + "battery", battery);
            connection.register_object (DEVICES + "mouse", mouse);
            connection.register_object (DEVICES + "sparse", sparse);
            connection.register_object ("/com/oculusdesktop/gala/BrightnessManager", brightness);
            connection.register_object ("/com/feralinteractive/GameMode", game_mode);
            connection.register_object ("/org/gnome/Shell", shell);
            connection.register_object ("/net/hadess/PowerProfiles", profiles);
            connection.register_object ("/org/freedesktop/portal/desktop", new FakePortal ());
            foreach (unowned var name in new string[] {
                "org.freedesktop.UPower", "com.oculusdesktop.gala.BrightnessManager",
                "com.feralinteractive.GameMode", "net.hadess.PowerProfiles", "org.freedesktop.portal.Desktop",
                "org.gnome.Shell"
            }) {
                connection.call_sync (
                    "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                    new Variant ("(su)", name, 0), null, DBusCallFlags.NONE, -1
                );
            }
        } catch (Error e) {
            error (e.message);
        }
        ready.push (true);
        new MainLoop (context).run ();
    }

    public void changed (string path, string iface, string property, Variant value) {
        var values = new VariantBuilder (new VariantType ("a{sv}"));
        values.add ("{sv}", property, value);
        string[] invalidated = {};
        try {
            connection.emit_signal (
                null, path, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                new Variant ("(s@a{sv}^as)", iface, values.end (), invalidated)
            );
        } catch (Error e) {
            error (e.message);
        }
    }

    // Tells the indicator what the display device now says
    public void publish_display () {
        var values = new VariantBuilder (new VariantType ("a{sv}"));
        values.add ("{sv}", "State", new Variant.uint32 (display.state));
        values.add ("{sv}", "Percentage", new Variant.double (display.percentage));
        values.add ("{sv}", "TimeToEmpty", new Variant.int64 (display.time_to_empty));
        values.add ("{sv}", "TimeToFull", new Variant.int64 (display.time_to_full));
        string[] invalidated = {};
        try {
            connection.emit_signal (
                null, DEVICES + "DisplayDevice", "org.freedesktop.DBus.Properties", "PropertiesChanged",
                new Variant ("(s@a{sv}^as)", "org.freedesktop.UPower.Device", values.end (), invalidated)
            );
        } catch (Error e) {
            error (e.message);
        }
    }
}

public Fakes fakes;
private Power.Indicator? indicator;
private Gtk.Widget display_widget;
private Gtk.Widget popover;
private Gtk.Window window;

public delegate bool Condition ();

public void settle (uint ms = 100) {
    var loop = new MainLoop ();
    Timeout.add (ms, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

public void wait_for (Condition condition, string what) {
    var deadline = get_monotonic_time () + 8 * TimeSpan.SECOND;
    while (!condition ()) {
        if (get_monotonic_time () > deadline) {
            error ("Timed out waiting for %s", what);
        }
        settle (20);
    }
}

public void collect (Gtk.Widget widget, Type type, GenericArray<Gtk.Widget> into) {
    if (widget.get_type ().is_a (type)) {
        into.add (widget);
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        collect (child, type, into);
    }
}

public GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

private bool has_label (Gtk.Widget root, string text) {
    foreach (var widget in all (root, typeof (Gtk.Label))) {
        if (((Gtk.Label) widget).label == text) {
            return true;
        }
    }
    return false;
}

private string panel_icon () {
    return ((Gtk.Image) all (display_widget, typeof (Gtk.Image))[0]).icon_name;
}

private string panel_tooltip () {
    return display_widget.tooltip_markup ?? "";
}

private Gtk.Revealer percent_revealer () {
    return (Gtk.Revealer) all (display_widget, typeof (Gtk.Revealer))[0];
}

/* Each case has an indicator of its own in a window of its own, on services put back as they started. The indicator's
 * managers are one per program, so they are waited for to hear of it */
private void indicator_up (void* fixture) {
    foreach (unowned var id in new string[] { "io.elementary.panel.power", "io.elementary.settings-daemon.power" }) {
        var settings = new Settings (id);
        foreach (unowned var key in settings.settings_schema.list_keys ()) {
            settings.reset (key);
        }
    }

    fakes.set_battery ();
    fakes.publish_display ();
    fakes.upower.on_battery = true;
    fakes.changed (
        "/org/freedesktop/UPower", "org.freedesktop.UPower", "OnBattery", new Variant.boolean (true)
    );
    fakes.brightness.reset ();
    fakes.game_mode.client_count = 0;
    fakes.changed (
        "/com/feralinteractive/GameMode", "com.feralinteractive.GameMode", "ClientCount", new Variant.int32 (0)
    );

    var screens = Power.Services.BrightnessManager.get_default ();
    wait_for (
        () => screens.has_monitors && screens.get_n_monitors () == 2 && screens.get_monitor_brightness (0) == 0.4
            && screens.get_monitor_brightness (1) == 0.8 && screens.get_global_brightness () == 0.5,
        "the screens as they started"
    );

    var manager = Power.Services.DeviceManager.get_default ();
    wait_for (() => manager.has_battery && manager.display_device != null, "the battery");
    wait_for (
        () => manager.on_battery && manager.display_device.percentage == 55 && manager.display_device.state == 2,
        "the battery as it started"
    );
    wait_for (() => !Power.Services.GameModeManager.get_default ().active, "no game");
    fakes.profiles.forget ();

    var grabbed = fakes.shell.grabbed ();
    indicator = new Power.Indicator (true);
    display_widget = indicator.get_display_widget ();
    popover = indicator.get_widget ();
    var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
    box.append (display_widget);
    box.append (popover);
    window = new Gtk.Window () {
        child = box
    };
    window.present ();
    // Wingpanel grabs in the background: a key pressed before both are held goes to an earlier case's indicator
    wait_for (() => fakes.shell.grabbed () >= grabbed + 2, "the keys to be grabbed");
}

private void indicator_down (void* fixture) {
    // GLib also calls this for a case that a filtered run leaves out, which was never set up
    if (indicator == null) {
        return;
    }

    window.destroy ();
    indicator = null;
}

private void the_panel_shows_the_battery () {
    wait_for (() => panel_icon () == "battery-55-symbolic", "the battery icon");
    assert_true (indicator.visible);
    assert_true (has_label (display_widget, "55%"));
    assert_false (percent_revealer ().reveal_child);
    assert_true (panel_tooltip ().contains ("Battery: 55% remaining—2 hours until empty"));
    assert_true (panel_tooltip ().contains ("Middle-click to show percentage"));

    var settings = new Settings ("io.elementary.panel.power");
    settings.set_boolean ("show-percentage", true);
    wait_for (() => percent_revealer ().reveal_child, "the percentage");
    wait_for (() => panel_tooltip ().contains ("Middle-click to hide percentage"), "the other hint");
    settings.set_boolean ("show-percentage", false);
    wait_for (() => !percent_revealer ().reveal_child, "the percentage to go");
}

private void the_panel_spaces_the_battery_and_percentage () {
    wait_for (() => panel_icon () == "battery-55-symbolic", "the battery icon");
    var icon = all (display_widget, typeof (Gtk.Image))[0];
    var label = all (display_widget, typeof (Gtk.Label))[0];

    int display_min, display_nat, icon_min, icon_nat;
    display_widget.measure (Gtk.Orientation.HORIZONTAL, -1, out display_min, out display_nat, null, null);
    icon.measure (Gtk.Orientation.HORIZONTAL, -1, out icon_min, out icon_nat, null, null);
    assert_cmpint (display_nat, CompareOperator.EQ, icon_nat);

    var settings = new Settings ("io.elementary.panel.power");
    settings.set_boolean ("show-percentage", true);
    wait_for (() => percent_revealer ().child_revealed, "the percentage to reveal");

    Graphene.Rect icon_bounds = {};
    Graphene.Rect label_bounds = {};
    wait_for (() =>
        icon.compute_bounds (display_widget, out icon_bounds)
            && label.compute_bounds (display_widget, out label_bounds)
            && icon_bounds.get_width () > 0
            && label_bounds.get_width () > 0,
        "icon and percentage bounds"
    );

    var gap = label_bounds.get_x () - (icon_bounds.get_x () + icon_bounds.get_width ());
    assert_cmpfloat (gap, CompareOperator.GE, 6.0f);

    settings.set_boolean ("show-percentage", false);
    wait_for (() => !percent_revealer ().child_revealed, "the percentage to hide");
    display_widget.measure (Gtk.Orientation.HORIZONTAL, -1, out display_min, out display_nat, null, null);
    assert_cmpint (display_nat, CompareOperator.EQ, icon_nat);
}

private void the_panel_follows_charging_and_low_charge () {
    fakes.display.percentage = 12;
    fakes.publish_display ();
    wait_for (() => panel_icon () == "battery-20-symbolic", "a low battery");
    // A low battery shows its percentage even when that is turned off
    assert_true (percent_revealer ().reveal_child);

    fakes.display.percentage = 3;
    fakes.display.time_to_empty = 20 * 60;
    fakes.publish_display ();
    wait_for (() => panel_icon () == "battery-10-symbolic", "a nearly flat battery");

    fakes.display.state = 1;
    fakes.display.time_to_empty = 0;
    fakes.display.time_to_full = 45 * 60;
    fakes.display.percentage = 59;
    fakes.publish_display ();
    wait_for (() => panel_icon () == "battery-60-charging-symbolic", "charging");
    assert_false (percent_revealer ().reveal_child);
    // The words follow the charger at once, without waiting for the charge to change
    wait_for (() => panel_tooltip ().contains ("59% charged—45 minutes until full"), "the charging words");

    // And the other way round, when it is unplugged
    fakes.display.state = 2;
    fakes.display.time_to_empty = 3600;
    fakes.display.time_to_full = 0;
    fakes.publish_display ();
    wait_for (() => panel_tooltip ().contains ("59% remaining—1 hour until empty"), "the unplugged words");

    fakes.display.state = 4;
    fakes.display.time_to_full = 0;
    fakes.display.percentage = 100;
    fakes.publish_display ();
    wait_for (() => panel_tooltip ().contains ("Fully charged"), "a full battery");

    fakes.display.state = 5;
    fakes.display.percentage = 80;
    fakes.publish_display ();
    wait_for (() => panel_tooltip ().contains ("80%—Not charging"), "a waiting battery");

    fakes.display.state = 2;
    fakes.display.percentage = 56;
    fakes.display.time_to_empty = 30;
    fakes.publish_display ();
    fakes.display.percentage = 55;
    fakes.publish_display ();
    wait_for (() => panel_tooltip ().contains ("55% remaining—30 seconds until empty"), "discharging");
}

private string[] row_titles () {
    string[] titles = {};
    var list = (Gtk.ListBox) all (all (popover, typeof (Power.Widgets.DeviceList))[0], typeof (Gtk.ListBox))[0];
    for (var i = 0; list.get_row_at_index (i) != null; i++) {
        titles += ((Gtk.Label) all (list.get_row_at_index (i), typeof (Gtk.Label))[0]).label;
    }
    return titles;
}

private void the_popover_lists_batteries_as_they_come_and_go () {
    assert_cmpstr (string.joinv (",", row_titles ()), CompareOperator.EQ, "<b>Battery</b>");

    try {
        fakes.connection.emit_signal (
            null, "/org/freedesktop/UPower", "org.freedesktop.UPower", "DeviceAdded",
            new Variant ("(o)", DEVICES + "mouse")
        );
        wait_for (() => row_titles ().length == 2, "the mouse");
        // The computer's own battery stays first
        assert_cmpstr (string.joinv (",", row_titles ()), CompareOperator.EQ, "<b>Battery</b>,<b>Mouse</b>");
        assert_true (has_label (popover, "30% remaining"));

        fakes.connection.emit_signal (
            null, "/org/freedesktop/UPower", "org.freedesktop.UPower", "DeviceRemoved",
            new Variant ("(o)", DEVICES + "mouse")
        );
        wait_for (() => row_titles ().length == 1, "the mouse to go");
    } catch (Error e) {
        error (e.message);
    }
}

private Gtk.Scale[] sliders () {
    Gtk.Scale[] found = {};
    foreach (var widget in all (popover, typeof (Gtk.Scale))) {
        found += (Gtk.Scale) widget;
    }
    return found;
}

private void the_popover_sets_each_screen () {
    assert_cmpint (sliders ().length, CompareOperator.EQ, 2);
    assert_true (has_label (popover, "Screen 1 (Primary)"));
    assert_true (has_label (popover, "Screen 2"));
    assert_true (sliders ()[1].get_value () == 0.8);

    sliders ()[0].set_value (0.2);
    wait_for (() => fakes.brightness.value_of (0) == 0.2, "the screen to dim");

    // A change made elsewhere, such as by the keys, moves the slider
    fakes.brightness.monitor_brightness_changed (1, 0.3);
    wait_for (() => sliders ()[1].get_value () == 0.3, "the slider to follow");

    fakes.brightness.set_count (1);
    wait_for (() => sliders ().length == 1, "one screen left");
}

private void expect_warning (string text) {
    Test.expect_message ("io.elementary.panel.power", LogLevelFlags.LEVEL_WARNING, text);
}

private void a_failing_screen_is_only_warned_about () {
    var manager = Power.Services.BrightnessManager.get_default ();
    fakes.brightness.fail = true;

    expect_warning ("*Couldn't get 0 monitor's name: *No such monitor");
    expect_warning ("*Couldn't get 0 monitor's brightness: *No such monitor");
    expect_warning ("*Couldn't get 1 monitor's name: *No such monitor");
    expect_warning ("*Couldn't get 1 monitor's brightness: *No such monitor");
    fakes.brightness.monitors_changed ();
    wait_for (() => manager.get_monitor_name (1) == "", "the names to fail");
    assert_true (manager.get_monitor_brightness (1) == -1.0);
    Test.assert_expected_messages ();

    expect_warning ("*Coulnd't set 1 monitor's brightness: *No such monitor");
    expect_warning ("*Couldn't get 0 monitor's name: *");
    expect_warning ("*Couldn't get 0 monitor's brightness: *");
    expect_warning ("*Couldn't get 1 monitor's name: *");
    expect_warning ("*Couldn't get 1 monitor's brightness: *");
    var reads = AtomicInt.get (ref fakes.brightness.reads);
    manager.set_monitor_brightness (1, 0.5);
    // What the screens say is read again once the write is over
    wait_for (() => AtomicInt.get (ref fakes.brightness.reads) >= reads + 6, "the screens to be read again");
    settle ();
    Test.assert_expected_messages ();
}

private void press (string key) {
    var accelerators = new Settings ("io.elementary.panel.power").get_strv (key);
    assert_cmpuint (accelerators.length, CompareOperator.GT, 0);
    fakes.shell.press (accelerators[0]);
}

private void the_keys_show_the_new_brightness () {
    var shown = fakes.shell.levels ().length;
    press ("brightness-up");
    wait_for (() => fakes.shell.levels ().length == shown + 1, "the level");
    assert_true ((fakes.shell.levels ()[shown] - 0.6).abs () < 0.0001);
    press ("brightness-down");
    wait_for (() => fakes.shell.levels ().length == shown + 2, "the level again");
    assert_true ((fakes.shell.levels ()[shown + 1] - 0.5).abs () < 0.0001);
    // Both writes and the reading that follows them
    settle (300);
}

// Without screens, or before Gala has said what they are, there is no level to show
private void the_keys_show_nothing_without_screens () {
    var manager = Power.Services.BrightnessManager.get_default ();
    fakes.brightness.set_count (0);
    wait_for (() => !manager.has_monitors, "no screens");

    var shown = fakes.shell.levels ().length;
    var writes = AtomicInt.get (ref fakes.brightness.writes);
    press ("brightness-up");
    press ("brightness-down");
    settle (300);
    assert_cmpint (fakes.shell.levels ().length, CompareOperator.EQ, shown);
    assert_cmpint (AtomicInt.get (ref fakes.brightness.writes), CompareOperator.EQ, writes);
}

private void an_unreadable_brightness_is_not_shown () {
    var manager = Power.Services.BrightnessManager.get_default ();
    fakes.brightness.fail_global = true;
    expect_warning ("*Couldn't get global brightness: *");
    fakes.brightness.monitors_changed ();
    wait_for (() => manager.get_global_brightness () == -1.0, "the brightness to be lost");
    Test.assert_expected_messages ();

    var shown = fakes.shell.levels ().length;
    press ("brightness-up");
    settle (300);
    assert_cmpint (fakes.shell.levels ().length, CompareOperator.EQ, shown);
}

private void set_display_kind (uint32 kind) {
    fakes.display.kind = kind;
    fakes.changed (
        DEVICES + "DisplayDevice", "org.freedesktop.UPower.Device", "Type", new Variant.uint32 (kind)
    );
}

// A computer without a battery describes the screens in the tooltip
private void an_unreadable_brightness_is_not_in_the_tooltip () {
    var manager = Power.Services.BrightnessManager.get_default ();
    fakes.brightness.fail_global = true;
    expect_warning ("*Couldn't get global brightness: *");
    fakes.brightness.monitors_changed ();
    wait_for (() => manager.get_global_brightness () == -1.0, "the brightness to be lost");
    Test.assert_expected_messages ();

    set_display_kind (0);
    wait_for (() => !panel_tooltip ().contains ("Battery"), "no battery in the tooltip");
    var tooltip = panel_tooltip ();
    set_display_kind (2);
    settle ();
    assert_false (tooltip.contains ("-100"));
}

private Gtk.CheckButton mode (string label) {
    var list = all (popover, typeof (Power.Widgets.PowerModeList))[0];
    foreach (var widget in all (list, typeof (Gtk.CheckButton))) {
        if (has_label (widget, label)) {
            return (Gtk.CheckButton) widget;
        }
    }
    error ("No mode called %s", label);
}

private void power_modes_are_kept_for_battery_and_mains () {
    var settings = new Settings ("io.elementary.settings-daemon.power");
    wait_for (() => all (popover, typeof (Gtk.CheckButton)).length == 3, "the modes");
    // On battery
    wait_for (() => mode ("Balanced").active, "the battery mode");
    mode ("Power Saver").activate ();
    wait_for (() => settings.get_string ("profile-on-good-battery") == "power-saver", "the choice to be kept");
    assert_cmpstr (settings.get_string ("profile-plugged-in"), CompareOperator.EQ, "performance");

    fakes.upower.on_battery = false;
    fakes.changed (
        "/org/freedesktop/UPower", "org.freedesktop.UPower", "OnBattery", new Variant.boolean (false)
    );
    wait_for (() => mode ("Performance").active, "the mains mode");
    mode ("Balanced").activate ();
    wait_for (() => settings.get_string ("profile-plugged-in") == "balanced", "the mains choice");
    assert_cmpstr (settings.get_string ("profile-on-good-battery"), CompareOperator.EQ, "power-saver");
}

private void game_mode_holds_performance () {
    var manager = Power.Services.GameModeManager.get_default ();
    assert_false (manager.active);

    fakes.game_mode.client_count = 1;
    fakes.changed (
        "/com/feralinteractive/GameMode", "com.feralinteractive.GameMode", "ClientCount", new Variant.int32 (1)
    );
    wait_for (() => manager.active, "game mode");
    assert_cmpstr (fakes.profiles.calls (), CompareOperator.EQ, "hold performance");
    assert_true (has_label (popover, "Game Mode is holding Performance"));

    fakes.game_mode.client_count = 0;
    fakes.changed (
        "/com/feralinteractive/GameMode", "com.feralinteractive.GameMode", "ClientCount", new Variant.int32 (0)
    );
    wait_for (() => !manager.active, "the game to end");
    assert_cmpstr (fakes.profiles.calls (), CompareOperator.EQ, "hold performance;release 7");
}

public static int main (string[] args) {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }

    // Starting the bus unsets DISPLAY, which GTK still needs to reach Xvfb
    var display = Environment.get_variable ("DISPLAY");
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }
    // The system services are fakes on the same private bus
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);

    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    // Kept, so that neither takes the test down when the private bus goes at the end
    DBusConnection session, system;
    try {
        session = Bus.get_sync (BusType.SESSION);
        system = Bus.get_sync (BusType.SYSTEM);
    } catch (IOError e) {
        error (e.message);
    }
    session.exit_on_close = false;
    system.exit_on_close = false;

    fakes = new Fakes (bus.get_bus_address ());

    // As in the panel, which has Granite up before any indicator. Left to the first widget that needs it, it would ask
    // the fake portal while GLib holds the lock the fakes' thread needs to answer
    Granite.init ();

    var suite = new TestSuite ("power");
    add_early_tests (suite);
    suite.add (new TestCase (
        "panel", indicator_up, (fixture) => the_panel_shows_the_battery (), indicator_down
    ));
    suite.add (new TestCase (
        "percentage-spacing", indicator_up, (fixture) => the_panel_spaces_the_battery_and_percentage (), indicator_down
    ));
    suite.add (new TestCase (
        "panel-states", indicator_up, (fixture) => the_panel_follows_charging_and_low_charge (), indicator_down
    ));
    suite.add (new TestCase (
        "devices", indicator_up, (fixture) => the_popover_lists_batteries_as_they_come_and_go (), indicator_down
    ));
    suite.add (new TestCase (
        "screens", indicator_up, (fixture) => the_popover_sets_each_screen (), indicator_down
    ));
    suite.add (new TestCase (
        "failing-screen", indicator_up, (fixture) => a_failing_screen_is_only_warned_about (), indicator_down
    ));
    suite.add (new TestCase (
        "keys", indicator_up, (fixture) => the_keys_show_the_new_brightness (), indicator_down
    ));
    suite.add (new TestCase (
        "keys-no-screens", indicator_up, (fixture) => the_keys_show_nothing_without_screens (), indicator_down
    ));
    suite.add (new TestCase (
        "keys-unreadable", indicator_up, (fixture) => an_unreadable_brightness_is_not_shown (), indicator_down
    ));
    suite.add (new TestCase (
        "tooltip-unreadable", indicator_up, (fixture) => an_unreadable_brightness_is_not_in_the_tooltip (),
        indicator_down
    ));
    suite.add (new TestCase (
        "modes", indicator_up, (fixture) => power_modes_are_kept_for_battery_and_mains (), indicator_down
    ));
    suite.add (new TestCase (
        "game-mode", indicator_up, (fixture) => game_mode_holds_performance (), indicator_down
    ));
    add_speed_tests (suite);
    TestSuite.get_root ().add_suite ((owned) suite);

    // Leaving at once: GTestDBus stops its daemon when this process is gone
    Process.exit (Test.run ());
}
