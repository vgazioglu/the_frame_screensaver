const Applet = imports.ui.applet;
const PopupMenu = imports.ui.popupMenu;
const GLib = imports.gi.GLib;
const St = imports.gi.St;
const Main = imports.ui.main;
const ByteArray = imports.byteArray;

const SERVICE_NAME = "the-frame-screensaver.service";
const APPLET_UUID = "the-frame-screensaver@vgazioglu";
const TIMEOUT_OPTIONS = [3, 5, 15, 30, 45, 60];
const SETTINGS_PATH = GLib.build_filenamev([
    GLib.get_home_dir(),
    ".config",
    "the_frame_screensaver",
    "settings.json",
]);
const APPLET_DIR = GLib.build_filenamev([
    GLib.get_home_dir(),
    ".local",
    "share",
    "cinnamon",
    "applets",
    APPLET_UUID,
]);
const ACTIVE_ICON_PATH = GLib.build_filenamev([APPLET_DIR, "icon-symbolic.svg"]);
const INACTIVE_ICON_PATH = GLib.build_filenamev([
    APPLET_DIR,
    "icon-inactive-symbolic.svg",
]);

function runSystemctl(action) {
    const [spawned, stdout, stderr, status] = GLib.spawn_sync(
        null,
        ["systemctl", "--user", action, SERVICE_NAME],
        null,
        GLib.SpawnFlags.SEARCH_PATH,
        null
    );
    if (!spawned) {
        throw new Error("systemctl komutu başlatılamadı.");
    }

    const output = ByteArray.toString(stdout).trim();
    const error = ByteArray.toString(stderr).trim();
    if (status !== 0) {
        throw new Error(error || output || "systemctl işlemi başarısız oldu.");
    }
    return output;
}

function readSettings() {
    if (!GLib.file_test(SETTINGS_PATH, GLib.FileTest.EXISTS)) {
        return {};
    }

    const [read, contents] = GLib.file_get_contents(SETTINGS_PATH);
    if (!read) {
        throw new Error("Ayar dosyası okunamadı.");
    }

    const settings = JSON.parse(ByteArray.toString(contents));
    if (settings === null || Array.isArray(settings) || typeof settings !== "object") {
        throw new Error("Ayar dosyasının biçimi geçersiz.");
    }
    return settings;
}

function saveIdleTimeout(minutes) {
    const settings = readSettings();
    settings.idleTimeoutMinutes = minutes;

    const directory = GLib.path_get_dirname(SETTINGS_PATH);
    if (!GLib.file_test(directory, GLib.FileTest.IS_DIR)) {
        GLib.mkdir_with_parents(directory, 0o755);
    }

    const written = GLib.file_set_contents(
        SETTINGS_PATH,
        JSON.stringify(settings, null, 2)
    );
    if (!written) {
        throw new Error("Ayar dosyası kaydedilemedi.");
    }
}

class TheFrameApplet extends Applet.IconApplet {
    constructor(metadata, orientation, panelHeight, instanceId) {
        super(orientation, panelHeight, instanceId);

        this._serviceActive = false;
        this._serviceEnabled = false;
        this._timeoutMinutes = 3;
        this._lastRenderedActive = null;

        this.menuManager = new PopupMenu.PopupMenuManager(this);
        this.menu = new Applet.AppletPopupMenu(this, orientation, St.Side.TOP);
        this.menuManager.addMenu(this.menu);

        this._serviceItem = new PopupMenu.PopupMenuItem("");
        this._serviceItem.connect("activate", () => this._toggleService());
        this.menu.addMenuItem(this._serviceItem);

        this._timeoutSubmenu = new PopupMenu.PopupSubMenuMenuItem(
            "Devreye girme süresi"
        );
        this._timeoutItems = [];
        for (const minutes of TIMEOUT_OPTIONS) {
            const item = new PopupMenu.PopupMenuItem("");
            item.connect("activate", () => this._selectTimeout(minutes));
            this._timeoutSubmenu.menu.addMenuItem(item);
            this._timeoutItems.push({ minutes, item });
        }
        this.menu.addMenuItem(this._timeoutSubmenu);

        this._startupItem = new PopupMenu.PopupMenuItem("");
        this._startupItem.connect("activate", () => this._toggleStartup());
        this.menu.addMenuItem(this._startupItem);

        this.menu.connect("open-state-changed", (_menu, isOpen) => {
            if (isOpen) {
                this._refresh();
            }
        });
        this._refresh();
    }

    _refresh() {
        try {
            this._serviceActive = runSystemctl("is-active") === "active";
        } catch (_error) {
            this._serviceActive = false;
        }
        try {
            const state = runSystemctl("is-enabled");
            this._serviceEnabled = state === "enabled" || state === "enabled-runtime";
        } catch (_error) {
            this._serviceEnabled = false;
        }

        this._serviceItem.label.text = this._serviceActive
            ? "Ekran koruyucuyu durdur"
            : "Ekran koruyucuyu başlat";
        this._startupItem.label.text = this._serviceEnabled
            ? "✓ Oturum açılışında başlat"
            : "Oturum açılışında başlat";

        try {
            const settings = readSettings();
            const timeout = settings.idleTimeoutMinutes;
            this._timeoutMinutes = TIMEOUT_OPTIONS.includes(timeout) ? timeout : 3;
            this._timeoutSubmenu.label.text =
                `Devreye girme süresi: ${this._timeoutMinutes} dakika`;
        } catch (_error) {
            this._timeoutSubmenu.label.text = "Devreye girme süresi: ayar okunamadı";
        }

        for (const { minutes, item } of this._timeoutItems) {
            item.label.text = minutes === this._timeoutMinutes
                ? `✓ ${minutes} dakika`
                : `${minutes} dakika`;
        }

        this._updateIcon();
    }

    _updateIcon() {
        const tooltip = this._serviceActive
            ? `The Frame ekran koruyucu (Aktif • ${this._timeoutMinutes} dk)`
            : "The Frame ekran koruyucu (Durduruldu)";
        this.set_applet_tooltip(tooltip);

        if (this._lastRenderedActive === this._serviceActive) {
            return;
        }

        const iconPath = this._serviceActive ? ACTIVE_ICON_PATH : INACTIVE_ICON_PATH;
        if (GLib.file_test(iconPath, GLib.FileTest.EXISTS)) {
            this.set_applet_icon_symbolic_path(iconPath);
        } else {
            this.set_applet_icon_symbolic_name("preferences-desktop-screensaver-symbolic");
        }
        this._lastRenderedActive = this._serviceActive;
    }

    _toggleService() {
        try {
            runSystemctl(this._serviceActive ? "stop" : "start");
            this._refresh();
        } catch (error) {
            Main.notifyError("The Frame", error.message);
        }
    }

    _toggleStartup() {
        try {
            runSystemctl(this._serviceEnabled ? "disable" : "enable");
            this._refresh();
        } catch (error) {
            Main.notifyError("The Frame", error.message);
        }
    }

    _selectTimeout(minutes) {
        try {
            saveIdleTimeout(minutes);
            this._timeoutMinutes = minutes;
            this._refresh();
        } catch (error) {
            Main.notifyError("The Frame", error.message);
        }
    }

    on_applet_clicked() {
        this.menu.toggle();
    }
}

function main(metadata, orientation, panelHeight, instanceId) {
    return new TheFrameApplet(metadata, orientation, panelHeight, instanceId);
}
