#!/usr/bin/env bash
# Tuỳ chọn: cài sẵn cấu hình Claude Code từ repo claude-sync (đặt trong local.conf).
# Mặc định CLAUDE_SYNC_REPO trống -> bỏ qua, giữ cấu hình mặc định của XPath Rescue.
. /xpath-src/chroot/lib.sh

if [ -z "${CLAUDE_SYNC_REPO:-}" ]; then
  log "Bỏ qua claude-sync (CLAUDE_SYNC_REPO trống)"
  exit 0
fi

step "Cấu hình Claude Code (claude-sync)"
id "$LIVE_USER" >/dev/null 2>&1 || die "Chưa có người dùng $LIVE_USER (stage 50-user chưa chạy?)"

repo_rel=".local/share/claude-sync/repo"
repo_abs="$UHOME/$repo_rel"
rm -rf "$repo_abs"
as_user 'mkdir -p ~/.local/share/claude-sync'

clone_claude_repo() {
  rm -rf "$repo_abs"
  local git_env=(
    "HOME=$UHOME"
    "USER=$LIVE_USER"
    "LOGNAME=$LIVE_USER"
    "SHELL=/usr/bin/zsh"
    "PATH=/usr/local/bin:/usr/bin:/bin"
    "LANG=C.UTF-8"
    "GIT_TERMINAL_PROMPT=0"
  )
  local auth_b64=""
  if [[ "$CLAUDE_SYNC_REPO" == https://github.com/* ]] && [ -n "${GITHUB_TOKEN:-}" ]; then
    auth_b64=$(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 -w0)
    git_env+=(
      "GIT_CONFIG_COUNT=1"
      "GIT_CONFIG_KEY_0=http.https://github.com/.extraheader"
      "GIT_CONFIG_VALUE_0=AUTHORIZATION: basic $auth_b64"
    )
  fi
  local rc=0
  runuser -u "$LIVE_USER" -- env -i "${git_env[@]}" \
    git -c credential.helper= clone --quiet "$CLAUDE_SYNC_REPO" "$repo_abs" || rc=$?
  unset auth_b64
  return "$rc"
}

retry clone_claude_repo || die "Không clone được $CLAUDE_SYNC_REPO (nếu là repo private trên GitHub, cần 'gh auth login' hoặc đặt GITHUB_TOKEN)"

! grep -qiE 'extraheader|authorization|gh[pousr]_|github_pat_' "$repo_abs/.git/config" || die "Phát hiện thông tin xác thực trong .git/config"
test "$(as_user "git -C ~/$repo_rel remote get-url origin")" = "$CLAUDE_SYNC_REPO" || die "Remote origin không khớp"
test -f "$repo_abs/bin/claude-sync" && test -f "$repo_abs/sync.json" || die "Repo thiếu bin/claude-sync hoặc sync.json"

dev="${CLAUDE_SYNC_DEVICE:-xpath-rescue-usb}"
as_user "python3 ~/$repo_rel/bin/claude-sync install --device $(printf '%q' "$dev") --no-timer"
rm -rf "$UHOME/.claude/backups/claude-sync"

as_user "python3 - ~/$repo_rel" <<'PY'
import json
import os
import runpy
import sys
from pathlib import Path

home = Path.home()
repo = Path(sys.argv[1])
config = json.loads((repo / "sync.json").read_text(encoding="utf-8"))
sync = runpy.run_path(str(repo / "bin/claude-sync"))

units = home / ".config/systemd/user"
wants = units / "timers.target.wants"
wants.mkdir(parents=True, exist_ok=True)
(units / "claude-sync.service").write_text(sync["SERVICE"], encoding="utf-8")
(units / "claude-sync.timer").write_text(sync["TIMER"], encoding="utf-8")
timer_link = wants / "claude-sync.timer"
if timer_link.is_symlink() or timer_link.exists():
    timer_link.unlink()
timer_link.symlink_to("../claude-sync.timer")

for rel in config["files"]:
    target = home / rel
    content = target.read_text(encoding="utf-8")
    assert content == sync["render"](rel), f"Nội dung không khớp: {rel}"
    assert "__HOME__" not in content, f"Còn __HOME__ trong: {rel}"
    if os.access(repo / "home" / rel, os.X_OK):
        assert os.access(target, os.X_OK), f"Thiếu quyền thực thi: {rel}"

zshrc = (home / ".zshrc").read_text(encoding="utf-8")
assert zshrc.count(config["shell_alias"]) == 1, "Alias claude trong .zshrc không đúng"
for cmd in ("claude-sync", "claude-prompt-diff"):
    bin_link = home / ".local/bin" / cmd
    assert bin_link.resolve() == (repo / "bin" / cmd), f"Symlink sai: {cmd}"
    assert os.access(bin_link, os.X_OK), f"Thiếu quyền thực thi: {cmd}"
assert timer_link.resolve() == (units / "claude-sync.timer"), "Timer symlink sai"
print(f"Đã kiểm tra {len(config['files'])} tệp, alias claude và timer claude-sync.")
PY

status_out=$(as_user 'claude-sync status')
printf '%s\n' "$status_out"
if printf '%s\n' "$status_out" | grep -Eq '^[[:space:]]*(thiếu|ghi dở|đã sửa cục bộ)[[:space:]]'; then
  die "Trạng thái claude-sync chưa sạch sau khi cài"
fi
ok "claude-sync: $(as_user "git -C ~/$repo_rel log -1 --format='%h %s'")"
