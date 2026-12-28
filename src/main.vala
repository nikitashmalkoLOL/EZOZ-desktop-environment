using Gtk;

class Shell : Gtk.Application {
    Gtk.Window? launcher = null;
    Gtk.Window? settings = null;
    Gtk.Window background;
    Box task_box;
    HashTable<uint, Button> task_buttons = new HashTable<uint, Button> (direct_hash, direct_equal);
    Tasks.Func on_task;
    CssProvider css = new CssProvider ();
    KeyFile conf = new KeyFile ();
    string conf_path = Path.build_filename (Environment.get_user_config_dir (), "ezoz-mini", "settings.ini");

    public Shell () {
        Object (application_id: "org.ezoz.Shell", flags: ApplicationFlags.HANDLES_COMMAND_LINE);
    }

    public override int command_line (ApplicationCommandLine cmd) {
        var args = cmd.get_arguments ();
        activate ();
        if ("--launcher" in args) toggle_launcher ();
        if ("--settings" in args) show_settings ();
        if ("--files" in args) {
            File dir = File.new_for_path (Environment.get_home_dir ());
            if (args.length > 2) dir = cmd.create_file_for_arg (args[2]);
            show_files (dir);
        }
        return 0;
    }

    public override void activate () {
        if (get_windows ().length () > 0) return;
        try { conf.load_from_file (conf_path, KeyFileFlags.NONE); }
        catch (Error e) { debug (e.message); }
        StyleContext.add_provider_for_display (Gdk.Display.get_default (), css,
            STYLE_PROVIDER_PRIORITY_APPLICATION);
        apply_theme (is_dark ());
        make_background ();
        make_panel ();
        hold ();
    }

    bool is_dark () {
        try { return conf.get_boolean ("ui", "dark"); }
        catch (KeyFileError e) { return true; }
    }

    void save () {
        try {
            DirUtils.create_with_parents (Path.get_dirname (conf_path), 0755);
            conf.save_to_file (conf_path);
        } catch (FileError e) { warning (e.message); }
    }

    void apply_theme (bool dark) {
        var bg = dark ? "#1e1e28" : "#f4f4f7";
        var fg = dark ? "#eeeeee" : "#202028";
        css.load_from_string (
            ".bg { background: linear-gradient(135deg, #1e1b4b, #0f766e); }" +
            ".launcher { background: alpha(black, 0.5); }" +
            ".panel, .box { background: %s; color: %s; }".printf (bg, fg) +
            ".panel button { margin: 3px; }" +
            ".panel button.active { border-bottom: 3px solid #6d5dfc; }" +
            ".box { border-radius: 18px; padding: 18px; }");
        Gtk.Settings.get_default ().gtk_application_prefer_dark_theme = dark;
        // Тема для остальных GTK-приложений
        set_system ("color-scheme", dark ? "prefer-dark" : "prefer-light");
        set_system ("gtk-theme", dark ? "Adwaita-dark" : "Adwaita");
    }

    void set_system (string key, string value) {
        try {
            Process.spawn_command_line_async (
                "gsettings set org.gnome.desktop.interface %s %s".printf (key, value));
        } catch (SpawnError e) { warning (e.message); }
    }

    void show_wallpaper () {
        background.child = null;
        try {
            var path = conf.get_string ("ui", "wallpaper");
            if (FileUtils.test (path, FileTest.EXISTS)) {
                var pic = new Picture.for_filename (path);
                pic.content_fit = ContentFit.COVER;
                background.child = pic;
            }
        } catch (KeyFileError e) { debug (e.message); }
    }

    void pick_wallpaper () {
        var filter = new FileFilter ();
        filter.name = "Изображения";
        filter.add_mime_type ("image/*");
        var dialog = new FileDialog ();
        dialog.default_filter = filter;
        dialog.open.begin (settings, null, (obj, res) => {
            try {
                var path = dialog.open.end (res).get_path ();
                if (path == null) return;
                conf.set_string ("ui", "wallpaper", path);
                save ();
                show_wallpaper ();
            } catch (Error e) { debug (e.message); }
        });
    }

    void show_settings () {
        if (settings != null) { settings.present (); return; }
        settings = new Gtk.Window ();
        add_window (settings);
        settings.title = "Настройки EZOZ";
        settings.icon_name = "ezoz-settings";
        settings.set_default_size (520, 520);
        settings.close_request.connect (() => { settings = null; return false; });

        var box = new Box (Orientation.VERTICAL, 10);
        box.margin_top = box.margin_bottom = box.margin_start = box.margin_end = 18;

        var dark = new CheckButton.with_label ("Тёмная тема");
        dark.active = is_dark ();
        dark.toggled.connect (() => {
            conf.set_boolean ("ui", "dark", dark.active);
            save ();
            apply_theme (dark.active);
        });
        box.append (dark);

        add_wallpaper_list (box);
        add_button (box, "Другая картинка…", pick_wallpaper);
        add_button (box, "Стандартные обои", () => {
            conf.set_string ("ui", "wallpaper", "");
            save ();
            show_wallpaper ();
        });
        var keys = Path.build_filename (Path.get_dirname (conf_path), "rc.xml");
        add_button (box, "Изменить горячие клавиши", () => {
            try { AppInfo.launch_default_for_uri (File.new_for_path (keys).get_uri (), null); }
            catch (Error e) { warning (e.message); }
        });
        add_button (box, "Применить клавиши", () => {
            try { Process.spawn_command_line_async ("labwc --reconfigure"); }
            catch (SpawnError e) { warning (e.message); }
        });

        settings.child = box;
        settings.present ();
    }

    void add_wallpaper_list (Box box) {
        var path = Path.build_filename (Environment.get_user_data_dir (), "ezoz-mini", "wallpapers");
        DirUtils.create_with_parents (path, 0755);
        var files = new GenericArray<string> ();
        try {
            var dir = Dir.open (path);
            string? name;
            while ((name = dir.read_name ()) != null) {
                var low = name.down ();
                if (low.has_suffix (".png") || low.has_suffix (".jpg") || low.has_suffix (".jpeg"))
                    files.add (Path.build_filename (path, name));
            }
        } catch (FileError e) { warning (e.message); }
        files.sort (strcmp);

        var grid = new FlowBox ();
        grid.valign = Align.START;
        grid.max_children_per_line = 3;
        for (int i = 0; i < files.length; i++) {
            try {
                var pix = new Gdk.Pixbuf.from_file_at_scale (files[i], 280, 180, true);
                var img = new Image.from_paintable (Gdk.Texture.for_pixbuf (pix));
                img.pixel_size = 140;
                img.tooltip_text = files[i];
                grid.append (img);
            } catch (Error e) { warning (e.message); }
        }
        grid.child_activated.connect ((c) => {
            conf.set_string ("ui", "wallpaper", ((Image) c.child).tooltip_text);
            save ();
            show_wallpaper ();
        });
        var scroll = new ScrolledWindow ();
        scroll.vexpand = true;
        scroll.child = grid;
        box.append (scroll);
        add_button (box, "Открыть папку обоев", () => show_files (File.new_for_path (path)));
    }

    void show_files (File start) {
        var win = new Gtk.Window ();
        add_window (win);
        win.title = "Проводник EZOZ";
        win.icon_name = "ezoz-files";
        win.set_default_size (820, 540);

        var current = start;
        uint request = 0;
        var location = new Label ("");
        location.ellipsize = Pango.EllipsizeMode.START;
        var list = new ListBox ();
        var items = new GenericArray<File> ();
        var folders = new GenericArray<bool> ();

        Action refresh = () => {
            var mine = ++request;
            location.label = "Загрузка…";
            list.remove_all ();
            items.remove_range (0, items.length);
            folders.remove_range (0, folders.length);
            var dir = current;
            list_dir.begin (dir, (o, res) => {
                try {
                    var infos = list_dir.end (res);
                    if (mine != request) return;
                    location.label = dir.get_path () ?? dir.get_uri ();
                    for (int i = 0; i < infos.length; i++) {
                        var info = infos[i];
                        list.append (file_row (info.get_icon (), info.get_display_name ()));
                        items.add (dir.get_child (info.get_name ()));
                        folders.add (info.get_file_type () == FileType.DIRECTORY);
                    }
                } catch (Error e) {
                    if (mine == request) location.label = e.message;
                }
            });
        };
        Picked go = (f) => { current = f; refresh (); };

        list.row_activated.connect ((row) => {
            var f = items[row.get_index ()];
            if (folders[row.get_index ()]) { go (f); return; }
            try { AppInfo.launch_default_for_uri (f.get_uri (), null); }
            catch (Error e) { location.label = e.message; }
        });

        var side = new Box (Orientation.VERTICAL, 2);
        side.margin_top = side.margin_bottom = side.margin_start = side.margin_end = 6;
        var monitor = VolumeMonitor.get ();

        Action fill = () => {
            Widget? child;
            while ((child = side.get_first_child ()) != null) side.remove (child);

            place (side, "Домой", "user-home", () => go (File.new_for_path (Environment.get_home_dir ())));
            UserDirectory[] dirs = { UserDirectory.DOWNLOAD, UserDirectory.DOCUMENTS,
                UserDirectory.PICTURES, UserDirectory.VIDEOS, UserDirectory.MUSIC };
            string[] names = { "Загрузки", "Документы", "Изображения", "Видео", "Музыка" };
            string[] icons = { "folder-download", "folder-documents", "folder-pictures",
                "folder-videos", "folder-music" };
            for (int i = 0; i < dirs.length; i++) {
                unowned string? path = Environment.get_user_special_dir (dirs[i]);
                if (path == null) continue;
                var folder = File.new_for_path (path);
                place (side, names[i], icons[i], () => go (folder));
            }

            side.append (new Separator (Orientation.HORIZONTAL));
            place (side, "Система", "drive-harddisk", () => go (File.new_for_path ("/")));
            foreach (var v in monitor.get_volumes ()) {
                var volume = v;
                var row = place (side, volume.get_name (), "drive-removable-media", () => {
                    var mounted = volume.get_mount ();
                    if (mounted != null) { go (mounted.get_root ()); return; }
                    location.label = "Подключение…";
                    volume.mount.begin (MountMountFlags.NONE, new Gtk.MountOperation (win), null, (o, res) => {
                        try {
                            volume.mount.end (res);
                            var m = volume.get_mount ();
                            if (m != null) go (m.get_root ());
                        } catch (Error e) { location.label = e.message; }
                    });
                });
                var m = volume.get_mount ();
                if (m != null) eject_button (row, m, location);
            }
            // Подключения без тома: сетевые папки и некоторые телефоны
            foreach (var m in monitor.get_mounts ()) {
                if (m.get_volume () != null || m.is_shadowed ()) continue;
                var mount = m;
                var row = place (side, mount.get_name (), "phone", () => go (mount.get_root ()));
                eject_button (row, mount, location);
            }
        };

        ulong[] handlers = {};
        handlers += monitor.volume_added.connect (() => fill ());
        handlers += monitor.volume_removed.connect (() => fill ());
        handlers += monitor.mount_added.connect (() => fill ());
        handlers += monitor.mount_removed.connect (() => fill ());
        win.close_request.connect (() => {
            foreach (var id in handlers) monitor.disconnect (id);
            handlers = {};
            return false;
        });

        var header = new HeaderBar ();
        var up = new Button.from_icon_name ("go-up-symbolic");
        up.clicked.connect (() => {
            var parent = current.get_parent ();
            if (parent != null) go (parent);
        });
        header.pack_start (up);
        header.title_widget = location;
        win.set_titlebar (header);

        var side_scroll = new ScrolledWindow ();
        side_scroll.child = side;
        side_scroll.hexpand = false;
        side_scroll.set_size_request (210, -1);
        var scroll = new ScrolledWindow ();
        scroll.child = list;
        scroll.hexpand = true;
        var body = new Box (Orientation.HORIZONTAL, 0);
        body.append (side_scroll);
        body.append (new Separator (Orientation.VERTICAL));
        body.append (scroll);
        win.child = body;
        fill ();
        refresh ();
        win.present ();
    }

    async GenericArray<FileInfo> list_dir (File dir) throws Error {
        var all = new GenericArray<FileInfo> ();
        var en = yield dir.enumerate_children_async ("standard::*", FileQueryInfoFlags.NONE);
        while (true) {
            var batch = yield en.next_files_async (100);
            if (batch == null) break;
            foreach (var info in batch)
                if (!info.get_name ().has_prefix (".")) all.add (info);
        }
        all.sort ((a, b) => {
            bool x = a.get_file_type () == FileType.DIRECTORY;
            bool y = b.get_file_type () == FileType.DIRECTORY;
            if (x != y) return x ? -1 : 1;
            return a.get_display_name ().collate (b.get_display_name ());
        });
        return all;
    }

    Box file_row (Icon icon, string name) {
        var row = new Box (Orientation.HORIZONTAL, 10);
        var image = new Image.from_gicon (icon);
        image.pixel_size = 24;
        row.append (image);
        var label = new Label (name);
        label.ellipsize = Pango.EllipsizeMode.END;
        row.append (label);
        return row;
    }

    Box place (Box side, string name, string icon, owned Action action) {
        var row = new Box (Orientation.HORIZONTAL, 2);
        var button = new Button ();
        button.has_frame = false;
        button.hexpand = true;
        button.child = file_row (new ThemedIcon (icon), name);
        button.clicked.connect (() => action ());
        row.append (button);
        side.append (row);
        return row;
    }

    void eject_button (Box row, Mount mount, Label status) {
        if (!mount.can_eject () && !mount.can_unmount ()) return;
        var button = new Button.from_icon_name ("media-eject-symbolic");
        button.has_frame = false;
        button.clicked.connect (() => {
            if (mount.can_eject ())
                mount.eject_with_operation.begin (MountUnmountFlags.NONE, null, null, (o, res) => {
                    try { mount.eject_with_operation.end (res); }
                    catch (Error e) { status.label = e.message; }
                });
            else
                mount.unmount_with_operation.begin (MountUnmountFlags.NONE, null, null, (o, res) => {
                    try { mount.unmount_with_operation.end (res); }
                    catch (Error e) { status.label = e.message; }
                });
        });
        row.append (button);
    }

    delegate void Action ();
    delegate void Picked (File file);

    void add_button (Box box, string title, owned Action action) {
        var b = new Button.with_label (title);
        b.clicked.connect (() => action ());
        box.append (b);
    }

    Gtk.Window layer_window (GtkLayerShell.Layer layer) {
        var win = new Gtk.Window ();
        add_window (win);
        GtkLayerShell.init_for_window (win);
        GtkLayerShell.set_layer (win, layer);
        return win;
    }

    void anchor_all (Gtk.Window win) {
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.TOP, true);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.BOTTOM, true);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.LEFT, true);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.RIGHT, true);
    }

    void make_background () {
        var win = layer_window (GtkLayerShell.Layer.BACKGROUND);
        anchor_all (win);
        GtkLayerShell.set_exclusive_zone (win, -1);
        win.add_css_class ("bg");
        background = win;
        show_wallpaper ();
        win.present ();
    }

    void make_panel () {
        var win = layer_window (GtkLayerShell.Layer.TOP);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.BOTTOM, true);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.LEFT, true);
        GtkLayerShell.set_anchor (win, GtkLayerShell.Edge.RIGHT, true);
        GtkLayerShell.auto_exclusive_zone_enable (win);
        win.add_css_class ("panel");

        var bar = new CenterBox ();
        var menu = new Button.with_label ("☰ Пуск");
        menu.clicked.connect (toggle_launcher);
        var left = new Box (Orientation.HORIZONTAL, 0);
        left.append (menu);
        var gear = new Button ();
        gear.child = new Image.from_icon_name ("ezoz-settings");
        gear.clicked.connect (show_settings);
        var folder = new Button ();
        folder.child = new Image.from_icon_name ("ezoz-files");
        folder.clicked.connect (() => show_files (File.new_for_path (Environment.get_home_dir ())));
        left.append (folder);
        left.append (gear);
        left.append (new Separator (Orientation.VERTICAL));
        task_box = new Box (Orientation.HORIZONTAL, 0);
        left.append (task_box);
        bar.start_widget = left;
        on_task = update_task;
        Tasks.init (on_task);

        var clock = new Label ("");
        tick (clock);
        Timeout.add_seconds (5, () => { tick (clock); return Source.CONTINUE; });
        bar.center_widget = clock;

        var power = new Box (Orientation.VERTICAL, 4);
        add_power (power, "Выйти", "labwc --exit");
        add_power (power, "Перезагрузка", "systemctl reboot");
        add_power (power, "Выключить", "systemctl poweroff");
        var pop = new Popover ();
        pop.child = power;
        var pbtn = new MenuButton ();
        pbtn.icon_name = "system-shutdown-symbolic";
        pbtn.popover = pop;
        var right = new Box (Orientation.HORIZONTAL, 0);
        var wifi = new Button.from_icon_name ("network-wireless-symbolic");
        wifi.tooltip_text = "Wi-Fi";
        wifi.clicked.connect (() => open_dialog (new Net.Wifi ()));
        var bt = new Button.from_icon_name ("bluetooth-active-symbolic");
        bt.tooltip_text = "Bluetooth";
        bt.clicked.connect (() => open_dialog (new Net.Bluetooth ()));
        right.append (wifi);
        right.append (bt);
        right.append (pbtn);
        bar.end_widget = right;

        win.child = bar;
        win.present ();
    }

    void update_task (uint id, string app_id, string title, bool active, bool closed) {
        var button = task_buttons.lookup (id);
        if (closed) {
            if (button != null) task_box.remove (button);
            task_buttons.remove (id);
            return;
        }
        if (button == null) {
            button = new Button ();
            uint key = id;
            button.clicked.connect (() => Tasks.click (key));
            task_buttons.insert (id, button);
            task_box.append (button);
        }
        var icon = new Image.from_icon_name (app_id);
        foreach (var app in AppInfo.get_all ()) {
            var app_key = app.get_id ();
            if (app_key != null && app_key.down () == app_id.down () + ".desktop" && app.get_icon () != null) {
                icon.gicon = app.get_icon ();
                break;
            }
        }
        if (app_id == "org.ezoz.Shell")
            icon.icon_name = title == "Настройки EZOZ" ? "ezoz-settings" :
                title == "Wi-Fi" ? "network-wireless-symbolic" :
                title == "Bluetooth" ? "bluetooth-active-symbolic" : "ezoz-files";
        icon.pixel_size = 24;
        button.child = icon;
        button.tooltip_text = title;
        if (active) button.add_css_class ("active");
        else button.remove_css_class ("active");
    }

    void open_dialog (Gtk.Window window) {
        add_window (window);
        window.present ();
    }

    void tick (Label l) {
        l.label = new DateTime.now_local ().format ("%d.%m  %H:%M");
    }

    void add_power (Box box, string title, string command) {
        var b = new Button.with_label (title);
        b.clicked.connect (() => {
            try { Process.spawn_command_line_async (command); }
            catch (SpawnError e) { warning (e.message); }
        });
        box.append (b);
    }

    void close_launcher () {
        if (launcher == null) return;
        launcher.destroy ();
        launcher = null;
    }

    void launch (AppInfo app) {
        try { app.launch (null, Gdk.Display.get_default ().get_app_launch_context ()); }
        catch (Error e) { warning (e.message); }
        close_launcher ();
    }

    // Список читается заново при каждом открытии, новые программы видны сразу
    void toggle_launcher () {
        if (launcher != null) { close_launcher (); return; }

        launcher = layer_window (GtkLayerShell.Layer.OVERLAY);
        anchor_all (launcher);
        GtkLayerShell.set_keyboard_mode (launcher, GtkLayerShell.KeyboardMode.EXCLUSIVE);
        launcher.add_css_class ("launcher");

        var apps = new GenericArray<AppInfo> ();
        foreach (var a in AppInfo.get_all ())
            if (a.should_show ()) apps.add (a);
        apps.sort ((a, b) => a.get_display_name ().collate (b.get_display_name ()));

        var search = new SearchEntry ();
        search.placeholder_text = "Поиск приложений…";

        var grid = new FlowBox ();
        grid.valign = Align.START;
        grid.homogeneous = true;
        grid.max_children_per_line = 6;
        grid.selection_mode = SelectionMode.NONE;

        for (int i = 0; i < apps.length; i++) {
            var item = new Box (Orientation.VERTICAL, 6);
            var icon = new Image ();
            var gicon = apps[i].get_icon ();
            if (gicon != null) icon.gicon = gicon;
            else icon.icon_name = "application-x-executable";
            icon.pixel_size = 56;
            var name = new Label (apps[i].get_display_name ());
            name.ellipsize = Pango.EllipsizeMode.END;
            name.max_width_chars = 14;
            item.append (icon);
            item.append (name);
            grid.append (item);
        }

        grid.set_filter_func ((c) => apps[c.get_index ()].get_display_name ()
            .casefold ().contains (search.text.casefold ()));
        grid.child_activated.connect ((c) => launch (apps[c.get_index ()]));
        search.search_changed.connect (() => grid.invalidate_filter ());
        search.stop_search.connect (close_launcher);
        search.activate.connect (() => {
            var q = search.text.casefold ();
            for (int i = 0; i < apps.length; i++)
                if (apps[i].get_display_name ().casefold ().contains (q)) {
                    launch (apps[i]);
                    return;
                }
        });

        var keys = new EventControllerKey ();
        keys.propagation_phase = PropagationPhase.CAPTURE;
        keys.key_pressed.connect ((k, code, state) => {
            if (k != Gdk.Key.Escape) return false;
            close_launcher ();
            return true;
        });
        ((Widget) launcher).add_controller (keys);

        var scroll = new ScrolledWindow ();
        scroll.vexpand = true;
        scroll.child = grid;
        var box = new Box (Orientation.VERTICAL, 12);
        box.add_css_class ("box");
        box.halign = Align.CENTER;
        box.valign = Align.CENTER;
        box.set_size_request (760, 520);
        box.append (search);
        box.append (scroll);

        launcher.child = box;
        launcher.present ();
        search.grab_focus ();
    }

    public static int main (string[] args) {
        return new Shell ().run (args);
    }
}
