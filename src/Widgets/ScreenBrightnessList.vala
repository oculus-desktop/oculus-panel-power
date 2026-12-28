/*
 * Copyright 2026 elementary, Inc. (https://elementary.io)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

public class Power.Widgets.ScreenBrightnessList : Granite.Bin {
    private Power.Services.BrightnessManager brightness_manager;
    private Gtk.ListBox list_box;

    construct {
        brightness_manager = Power.Services.BrightnessManager.get_default ();

        list_box = new Gtk.ListBox () {
            selection_mode = Gtk.SelectionMode.NONE,
            show_separators = true
        };
        child = list_box;

        update_list ();

        brightness_manager.monitors_changed.connect (update_list);
    }

    /* Rows stay for the screens that are still there */
    private void update_list () {
        var count = brightness_manager.get_n_monitors ();
        for (int i = 0; i < count; i++) {
            var row = list_box.get_row_at_index (i);
            if (row == null) {
                list_box.append (new ScreenBrightnessRow (i));
            } else {
                ((ScreenBrightnessRow) row.child).update ();
            }
        }

        unowned Gtk.ListBoxRow? extra;
        while ((extra = list_box.get_row_at_index (count)) != null) {
            list_box.remove (extra);
        }
    }
}
