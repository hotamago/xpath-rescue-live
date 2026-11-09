// XPath SSH — nút bật/tắt máy chủ SSH trong Quick Settings.
// Mọi việc thật do lệnh /usr/local/bin/xpath-ssh làm (bật/tắt qua pkexec + polkit),
// extension chỉ hiển thị trạng thái, IP và lệnh kết nối (bấm để copy).
import GObject from 'gi://GObject';
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import St from 'gi://St';
import Clutter from 'gi://Clutter';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import {QuickMenuToggle, SystemIndicator} from 'resource:///org/gnome/shell/ui/quickSettings.js';

const CLI = '/usr/local/bin/xpath-ssh';
const POLL_SECONDS = 5;

function run(argv) {
    return new Promise((resolve, reject) => {
        let proc;
        try {
            proc = Gio.Subprocess.new(argv,
                Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE);
        } catch (e) {
            reject(e);
            return;
        }
        proc.communicate_utf8_async(null, null, (p, res) => {
            try {
                const [, stdout, stderr] = p.communicate_utf8_finish(res);
                resolve({ok: p.get_successful(), stdout: stdout ?? '', stderr: stderr ?? ''});
            } catch (e) {
                reject(e);
            }
        });
    });
}

function infoItem(text) {
    return new PopupMenu.PopupMenuItem(text, {reactive: false, can_focus: false});
}

function copyItem(text, caption) {
    const item = new PopupMenu.PopupBaseMenuItem();
    const box = new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, x_expand: true});
    box.add_child(new St.Label({text: caption, style_class: 'xpath-ssh-caption'}));
    box.add_child(new St.Label({text, style_class: 'xpath-ssh-cmd'}));
    item.add_child(box);
    item.add_child(new St.Icon({icon_name: 'edit-copy-symbolic', style_class: 'popup-menu-icon'}));
    item.connect('activate', () => {
        St.Clipboard.get_default().set_text(St.ClipboardType.CLIPBOARD, text);
        Main.notify('Đã copy', text);
    });
    return item;
}

const SshToggle = GObject.registerClass(
class SshToggle extends QuickMenuToggle {
    _init(owner, gicon) {
        super._init({title: 'SSH', subtitle: 'Đang tắt', gicon, toggleMode: false});
        this._owner = owner;
        this.menu.setHeader(gicon, 'Máy chủ SSH', 'Cho máy khác kết nối vào để sửa lỗi');
        this.section = new PopupMenu.PopupMenuSection();
        this.menu.addMenuItem(this.section);
        this.connect('clicked', () => this._owner.toggle());
    }
});

const SshIndicator = GObject.registerClass(
class SshIndicator extends SystemIndicator {
    _init(ext) {
        super._init();
        const gicon = Gio.icon_new_for_string(`${ext.path}/icons/xpath-ssh-symbolic.svg`);

        this._indicator = this._addIndicator();
        this._indicator.gicon = gicon;
        this._indicator.visible = false;

        this._toggle = new SshToggle(this, gicon);
        this.quickSettingsItems.push(this._toggle);

        this._state = null;
        this._stateKey = '';
        this._busy = false;
        this._refreshing = false;
        this._destroyed = false;

        this._toggle.menu.connect('open-state-changed', (_m, open) => {
            if (open)
                this.refresh();
        });
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, POLL_SECONDS, () => {
            this.refresh();
            return GLib.SOURCE_CONTINUE;
        });
        this.connect('destroy', () => {
            this._destroyed = true;
            if (this._timer) {
                GLib.source_remove(this._timer);
                this._timer = 0;
            }
        });
        this.refresh();
    }

    async refresh() {
        if (this._refreshing || this._destroyed)
            return;
        this._refreshing = true;
        try {
            const r = await run([CLI, 'status', '--json']);
            if (!this._destroyed && r.ok)
                this._apply(JSON.parse(r.stdout));
        } catch (e) {
            console.warn(`[xpath-ssh] ${e}`);
        } finally {
            this._refreshing = false;
        }
    }

    async toggle() {
        if (this._busy)
            return;
        this._busy = true;
        const turnOn = !this._state?.active;
        this._toggle.subtitle = turnOn ? 'Đang bật…' : 'Đang tắt…';
        try {
            const r = await run([CLI, turnOn ? 'on' : 'off']);
            if (this._destroyed)
                return;
            if (!r.ok)
                Main.notifyError('XPath SSH', (r.stderr || 'Không đổi được trạng thái SSH').trim());
        } catch (e) {
            Main.notifyError('XPath SSH', `${e}`);
        }
        this._busy = false;
        this._stateKey = '';
        await this.refresh();
        if (turnOn && this._state?.active) {
            const c = this._state.commands[0];
            Main.notify('SSH đã bật',
                c ? `${c.cmd}\nMật khẩu: mật khẩu đăng nhập của ${this._state.user}`
                    : 'Chưa có địa chỉ IP — kiểm tra kết nối mạng');
        }
    }

    _apply(st) {
        this._state = st;
        this._indicator.visible = st.active;
        this._toggle.checked = st.active;
        if (!this._busy) {
            this._toggle.subtitle = !st.active ? 'Đang tắt'
                : st.sessions ? `${st.sessions} phiên đang kết nối`
                    : st.addresses[0]?.ip ?? 'Chưa có IP';
        }

        // Chỉ dựng lại menu khi thông tin đổi (tránh nháy khi đang mở menu)
        const key = JSON.stringify(st);
        if (key === this._stateKey)
            return;
        this._stateKey = key;

        const sec = this._toggle.section;
        // Bỏ trạng thái "đang trỏ chuột" trước khi huỷ item: nếu không, menu cha giữ tham
        // chiếu _activeMenuItem tới item đã huỷ -> "has been already disposed" khi rê chuột tiếp
        for (const item of sec._getMenuItems()) {
            if (item.active)
                item.active = false;
        }
        sec.removeAll();
        if (!st.active) {
            sec.addMenuItem(infoItem('SSH đang tắt (mặc định, để an toàn).'));
            sec.addMenuItem(infoItem('Bật lên để máy khác kết nối vào sửa lỗi.'));
            return;
        }
        if (!st.commands.length)
            sec.addMenuItem(infoItem('Chưa có địa chỉ IP — kiểm tra kết nối mạng.'));
        for (const c of st.commands)
            sec.addMenuItem(copyItem(c.cmd, c.label));
        sec.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        sec.addMenuItem(infoItem(`Mật khẩu: như khi đăng nhập ${st.user}`));
        if (st.fingerprint)
            sec.addMenuItem(copyItem(st.fingerprint, 'Host key (đối chiếu khi máy kia hỏi)'));
        sec.addMenuItem(infoItem(st.sessions
            ? `Đang kết nối: ${st.peers.join(', ')}`
            : 'Chưa có phiên nào kết nối'));
    }
});

export default class XPathSshExtension extends Extension {
    enable() {
        this._indicator = new SshIndicator(this);
        Main.panel.statusArea.quickSettings.addExternalIndicator(this._indicator);
    }

    disable() {
        this._indicator.quickSettingsItems.forEach(item => item.destroy());
        this._indicator.destroy();
        this._indicator = null;
    }
}
