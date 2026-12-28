// Окна Wi-Fi и Bluetooth поверх nmcli и bluetoothctl
using Gtk;

namespace Net {
    async string run (string[] argv, string? input = null) {
        try {
            var p = new Subprocess.newv (argv, SubprocessFlags.STDIN_PIPE |
                SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_MERGE);
            string? output;
            yield p.communicate_utf8_async (input, null, out output, null);
            return output ?? "";
        } catch (Error e) {
            return e.message;
        }
    }

    class Dialog : Gtk.Window {
        protected Box box = new Box (Orientation.VERTICAL, 8);
        protected ListBox list = new ListBox ();
        protected Label status = new Label ("");

        protected void build (string name) {
            title = name;
            set_default_size (380, 440);
            box.margin_top = box.margin_bottom = box.margin_start = box.margin_end = 12;
            var scroll = new ScrolledWindow ();
            scroll.vexpand = true;
            scroll.child = list;
            status.wrap = true;
            box.append (scroll);
            box.append (status);
            child = box;
        }

        protected Button button (Box to, string text) {
            var b = new Button.with_label (text);
            to.append (b);
            return b;
        }
    }

    class Wifi : Dialog {
        string[] names = {};
        PasswordEntry password = new PasswordEntry ();

        public Wifi () {
            build ("Wi-Fi");
            password.placeholder_text = "Пароль (для новой сети), потом клик по сети";
            password.show_peek_icon = true;
            box.prepend (password);
            var row = new Box (Orientation.HORIZONTAL, 6);
            row.homogeneous = true;
            button (row, "Включить").clicked.connect (() => radio.begin ("on"));
            button (row, "Выключить").clicked.connect (() => radio.begin ("off"));
            button (row, "Обновить").clicked.connect (() => scan.begin ());
            box.prepend (row);
            list.row_activated.connect ((r) => connect_to.begin (names[r.get_index ()]));
            scan.begin ();
        }

        async void radio (string state) {
            yield run ({ "nmcli", "radio", "wifi", state });
            yield scan ();
        }

        async void scan () {
            status.label = "Поиск сетей…";
            var output = yield run ({ "nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID",
                                      "device", "wifi", "list", "--rescan", "yes" });
            list.remove_all ();
            names = {};
            foreach (var line in output.split ("\n")) {
                var f = line.split (":", 4);
                if (f.length < 4 || f[3] == "") continue;
                var ssid = f[3].replace ("\\:", ":").replace ("\\\\", "\\");
                if (ssid in names) continue;
                names += ssid;
                var label = new Label ("%s%s  %s%%%s".printf (f[0] == "*" ? "✔ " : "",
                    ssid, f[1], f[2] == "" ? "" : "  🔒"));
                label.xalign = 0;
                list.append (label);
            }
            status.label = names.length == 0 ? "Сети не найдены.\n" + output : "";
        }

        async void connect_to (string ssid) {
            status.label = "Подключение к " + ssid + "…";
            // Пароль передаётся через stdin, чтобы не светиться в списке процессов
            var output = yield run ({ "nmcli", "--ask", "device", "wifi", "connect", ssid },
                                    password.text + "\n");
            password.text = "";
            yield scan ();
            status.label = output.strip ();
        }
    }

    class Bluetooth : Dialog {
        string[] macs = {};
        string connected = "";

        public Bluetooth () {
            build ("Bluetooth");
            var row = new Box (Orientation.HORIZONTAL, 6);
            row.homogeneous = true;
            button (row, "Включить").clicked.connect (() => power.begin ("on"));
            button (row, "Выключить").clicked.connect (() => power.begin ("off"));
            button (row, "Искать").clicked.connect (() => scan.begin ());
            box.prepend (row);
            list.row_activated.connect ((r) => toggle.begin (macs[r.get_index ()]));
            refresh.begin ();
        }

        async void power (string state) {
            var output = yield run ({ "bluetoothctl", "power", state });
            yield refresh ();
            status.label = output.strip ();
        }

        async void scan () {
            status.label = "Поиск 10 секунд… Включите режим сопряжения на устройстве.";
            yield run ({ "bluetoothctl", "--timeout", "10", "scan", "on" });
            yield refresh ();
        }

        async void refresh () {
            connected = yield run ({ "bluetoothctl", "devices", "Connected" });
            var output = yield run ({ "bluetoothctl", "devices" });
            list.remove_all ();
            macs = {};
            foreach (var line in output.split ("\n")) {
                var f = line.split (" ", 3);
                if (f.length < 3 || f[0] != "Device") continue;
                macs += f[1];
                var label = new Label ((f[1] in connected ? "✔ " : "") + f[2]);
                label.xalign = 0;
                list.append (label);
            }
            status.label = "Клик: подключить или отключить";
        }

        async void toggle (string mac) {
            status.label = "Подождите…";
            string output;
            if (mac in connected) {
                output = yield run ({ "bluetoothctl", "disconnect", mac });
            } else {
                yield run ({ "bluetoothctl", "--agent", "NoInputNoOutput", "pair", mac });
                yield run ({ "bluetoothctl", "trust", mac });
                output = yield run ({ "bluetoothctl", "connect", mac });
            }
            yield refresh ();
            status.label = output.strip ();
        }
    }
}
