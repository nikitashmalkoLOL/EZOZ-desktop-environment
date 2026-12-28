// Плеер, фото, редактор и терминал: ezoz-apps --player|--photos|--editor|--terminal [файл]
using Gtk;

string mode;
File? start_file = null;

Gtk.Window make (Gtk.Application app, string title, string icon, HeaderBar header) {
    var win = new ApplicationWindow (app);
    win.title = title;
    win.icon_name = icon;
    win.set_default_size (820, 540);
    win.set_titlebar (header);
    return win;
}

Button tool (HeaderBar header, string text) {
    var b = new Button.with_label (text);
    header.pack_start (b);
    return b;
}

delegate void Picked (File file);

void pick (Gtk.Window win, owned Picked done) {
    var dialog = new FileDialog ();
    dialog.open.begin (win, null, (o, res) => {
        try { done (dialog.open.end (res)); }
        catch (Error e) { debug (e.message); }
    });
}

void player (Gtk.Application app) {
    var header = new HeaderBar ();
    var win = make (app, "Плеер EZOZ", "ezoz-player", header);
    var video = new Video ();
    video.autoplay = true;
    Picked open = (f) => { video.file = f; win.title = f.get_basename (); };
    tool (header, "Открыть").clicked.connect (() => pick (win, (f) => open (f)));
    win.child = video;
    if (start_file != null) open (start_file);
    win.present ();
}

void photos (Gtk.Application app) {
    var header = new HeaderBar ();
    var win = make (app, "Фото EZOZ", "ezoz-photos", header);
    var picture = new Picture ();
    var files = new GenericArray<string> ();
    int index = 0;

    Picked open = (f) => {
        picture.file = f;
        win.title = f.get_basename ();
        files.remove_range (0, files.length);
        var folder = f.get_parent ();
        if (folder == null || folder.get_path () == null) return;
        try {
            var dir = Dir.open (folder.get_path ());
            string? name;
            while ((name = dir.read_name ()) != null) {
                var type = ContentType.guess (name, null, null);
                if (type.has_prefix ("image/"))
                    files.add (folder.get_child (name).get_path ());
            }
        } catch (FileError e) { warning (e.message); }
        files.sort (strcmp);
        for (int i = 0; i < files.length; i++)
            if (files[i] == f.get_path ()) index = i;
    };
    Picked show = (f) => { picture.file = f; win.title = f.get_basename (); };

    tool (header, "Открыть").clicked.connect (() => pick (win, (f) => open (f)));
    var prev = tool (header, "◀");
    var next = tool (header, "▶");
    prev.clicked.connect (() => {
        if (files.length == 0) return;
        index = (index + files.length - 1) % files.length;
        show (File.new_for_path (files[index]));
    });
    next.clicked.connect (() => {
        if (files.length == 0) return;
        index = (index + 1) % files.length;
        show (File.new_for_path (files[index]));
    });
    var keys = new EventControllerKey ();
    keys.propagation_phase = PropagationPhase.CAPTURE;
    keys.key_pressed.connect ((k, c, s) => {
        if (k == Gdk.Key.Left) { prev.clicked (); return true; }
        if (k == Gdk.Key.Right) { next.clicked (); return true; }
        return false;
    });
    ((Widget) win).add_controller (keys);
    win.child = picture;
    if (start_file != null) open (start_file);
    win.present ();
}

void editor (Gtk.Application app) {
    var header = new HeaderBar ();
    var win = make (app, "Редактор EZOZ", "ezoz-editor", header);
    var view = new TextView ();
    view.monospace = true;
    view.left_margin = view.right_margin = view.top_margin = 8;
    view.wrap_mode = Gtk.WrapMode.WORD_CHAR;
    var buffer = view.buffer;
    File? current = null;

    Picked load = (f) => {
        try {
            uint8[] data;
            f.load_contents (null, out data, null);
            // Не открываем двоичные файлы, чтобы не испортить их при сохранении
            if (!((string) data).validate (data.length)) {
                win.title = "Это не текстовый файл";
                return;
            }
            buffer.text = (string) data;
        } catch (Error e) {
            if (!(e is IOError.NOT_FOUND)) { win.title = e.message; return; }
            buffer.text = "";
        }
        current = f;
        buffer.set_modified (false);
        win.title = f.get_basename ();
    };

    Picked write = (f) => {
        try {
            f.replace_contents (buffer.text.data, null, false, FileCreateFlags.NONE, null);
            current = f;
            buffer.set_modified (false);
            win.title = f.get_basename ();
        } catch (Error e) { win.title = e.message; }
    };

    var save = tool (header, "Сохранить");
    save.clicked.connect (() => {
        if (current != null) { write (current); return; }
        var dialog = new FileDialog ();
        dialog.save.begin (win, null, (o, res) => {
            try { write (dialog.save.end (res)); }
            catch (Error e) { debug (e.message); }
        });
    });
    tool (header, "Открыть").clicked.connect (() => {
        if (buffer.get_modified ()) { win.title = "Сначала сохраните изменения"; return; }
        pick (win, (f) => load (f));
    });

    var keys = new EventControllerKey ();
    keys.key_pressed.connect ((k, code, state) => {
        // code 39 — клавиша S в любой раскладке
        if (code == 39 && Gdk.ModifierType.CONTROL_MASK in state) { save.clicked (); return true; }
        return false;
    });
    ((Widget) win).add_controller (keys);

    bool warned = false;
    buffer.changed.connect (() => warned = false);
    win.close_request.connect (() => {
        if (!buffer.get_modified () || warned) return false;
        warned = true;
        win.title = "Не сохранено! Закройте ещё раз, чтобы выйти без сохранения";
        return true;
    });

    var scroll = new ScrolledWindow ();
    scroll.child = view;
    win.child = scroll;
    if (start_file != null) load (start_file);
    win.present ();
}

void terminal (Gtk.Application app) {
    var header = new HeaderBar ();
    var win = make (app, "Терминал EZOZ", "ezoz-terminal", header);
    var term = new Vte.Terminal ();
    term.set_scrollback_lines (10000);
    tool (header, "Копировать").clicked.connect (() => term.copy_clipboard_format (Vte.Format.TEXT));
    tool (header, "Вставить").clicked.connect (() => term.paste_clipboard ());
    term.child_exited.connect (() => win.destroy ());
    var shell = Environment.get_variable ("SHELL") ?? "/bin/bash";
    term.spawn_async (Vte.PtyFlags.DEFAULT, Environment.get_home_dir (), { shell }, null,
        0, null, -1, null, null);
    var scroll = new ScrolledWindow ();
    scroll.child = term;
    win.child = scroll;
    win.present ();
    term.grab_focus ();
}

int main (string[] args) {
    mode = args.length > 1 ? args[1].replace ("--", "") : "editor";
    if (args.length > 2) start_file = File.new_for_commandline_arg (args[2]);
    var names = new HashTable<string, string> (str_hash, str_equal);
    names["player"] = "Player";
    names["photos"] = "Photos";
    names["editor"] = "Editor";
    names["terminal"] = "Terminal";
    if (!(mode in names)) return 1;
    // Свой app_id у каждой программы, чтобы на панели была своя иконка
    var app = new Gtk.Application ("org.ezoz." + names[mode], ApplicationFlags.NON_UNIQUE);
    app.activate.connect (() => {
        switch (mode) {
            case "player": player (app); break;
            case "photos": photos (app); break;
            case "terminal": terminal (app); break;
            default: editor (app); break;
        }
    });
    return app.run ();
}
