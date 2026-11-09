import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Dash from 'resource:///org/gnome/shell/ui/dash.js';

export default class DashIconSizeFix extends Extension {
    enable() {
        const proto = Dash.Dash.prototype;
        this._orig = proto._adjustIconSize;
        const orig = this._orig;
        proto._adjustIconSize = function (...args) {
            try {
                return orig.apply(this, args);
            } catch (e) {
                // Icon was mid-reload (e.g. after an icon-cache update from apt);
                // retry shortly instead of throwing inside the redraw queue.
                // Lỗi này lặp lại liên tục khi icon đang nạp lại -> chỉ ghi log lần đầu
                if (!this._iconSizeFixWarned) {
                    this._iconSizeFixWarned = true;
                    console.warn(`[dash-iconsize-fix] ${e} (bỏ qua các lần sau)`);
                }
                if (!this._iconSizeFixRetry) {
                    this._iconSizeFixRetry = setTimeout(() => {
                        this._iconSizeFixRetry = 0;
                        try { this._queueRedisplay(); } catch (_) {}
                    }, 300);
                }
                return undefined;
            }
        };
    }

    disable() {
        if (this._orig)
            Dash.Dash.prototype._adjustIconSize = this._orig;
        this._orig = null;
    }
}
