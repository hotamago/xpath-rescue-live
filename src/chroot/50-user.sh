#!/usr/bin/env bash
# Tạo sẵn người dùng live + cài các công cụ cấp người dùng bằng installer
# chính chủ (tải script ra file rồi chạy; xoá bản cũ để chạy lại stage được): oh-my-zsh, nvm/node, uv, Zed, Claude Code, Codex, Antigravity, omp.
# Home nằm sẵn trong squashfs nên khi boot không phải copy gì (khởi động nhanh).
. /xpath-src/chroot/lib.sh
step "Người dùng $LIVE_USER"

grps=()
for g in adm cdrom sudo dip plugdev users lpadmin netdev video render audio input kvm \
         wireshark dialout bluetooth; do
  getent group "$g" >/dev/null && grps+=("$g")
done
if ! id "$LIVE_USER" >/dev/null 2>&1; then
  useradd -m -u 1000 -U -s /usr/bin/zsh -c "$LIVE_USER_FULLNAME" "$LIVE_USER"
fi
usermod -s /usr/bin/zsh -G "$(IFS=,; echo "${grps[*]}")" "$LIVE_USER"
grep -q "^$LIVE_USER:" /etc/subuid || usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$LIVE_USER"

# Mật khẩu: casper xoá mật khẩu lúc boot -> xpath-live-user.service đặt lại từ hash này.
# LIVE_USER_PASSWORD_HASH (chuỗi crypt, ví dụ từ `openssl passwd -6`) được dùng thẳng, khỏi để mật khẩu rõ.
if [ -n "${LIVE_USER_PASSWORD_HASH:-}" ]; then
  case "$LIVE_USER_PASSWORD_HASH" in
    *[![:graph:]]*|*:*) die "LIVE_USER_PASSWORD_HASH có ký tự không hợp lệ" ;;
    '$'?*'$'*) hash=$LIVE_USER_PASSWORD_HASH ;;
    *) die "LIVE_USER_PASSWORD_HASH không phải chuỗi crypt (\$6\$… hoặc \$y\$…)" ;;
  esac
else
  hash=$(openssl passwd -6 "$LIVE_USER_PASSWORD")
fi
usermod -p "$hash" "$LIVE_USER"
install -d -m 700 /etc/xpath
printf '%s\n' "$hash" > /etc/xpath/live-user.hash
chmod 600 /etc/xpath/live-user.hash

# -----------------------------------------------------------------------------
step "oh-my-zsh + plugin"
as_user 'rm -rf ~/.oh-my-zsh && git clone -q --depth=1 https://github.com/ohmyzsh/ohmyzsh.git ~/.oh-my-zsh'
for repo in zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting zsh-users/zsh-completions Aloxaf/fzf-tab; do
  as_user "git clone -q --depth=1 https://github.com/$repo.git ~/.oh-my-zsh/custom/plugins/${repo#*/}"
done

step "nvm + Node.js ($NODE_VERSION) + npm global"
nvm_tag=$(retry gh_latest_tag nvm-sh/nvm)
as_user "curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/$nvm_tag/install.sh | PROFILE=/dev/null bash >/dev/null"
as_user ". ~/.nvm/nvm.sh && nvm install '$NODE_VERSION' >/dev/null && nvm alias default '$NODE_VERSION' && nvm use default >/dev/null \
         && npm install -g --no-fund --no-audit @openai/codex && npm cache clean --force >/dev/null 2>&1 && nvm cache clear >/dev/null"

step "uv (Python)"
as_user 'curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh >/dev/null'

step "Zed editor"
as_user 'curl -fsSL https://zed.dev/install.sh | sh >/dev/null'

for cli in $AI_CLIS; do
  case "$cli" in
    # Installer giữ mọi bản cũ trong ~/.local/share/claude/versions (~340 MB/bản) -> mỗi lần
    # build lại phình ISO; xoá trước khi cài, cài xong chỉ giữ bản mà ~/.local/bin/claude trỏ tới
    claude) step "Claude Code";  as_user 'rm -rf ~/.local/bin/claude ~/.local/share/claude/versions; curl -fsSL https://claude.ai/install.sh -o /tmp/i-claude.sh && bash /tmp/i-claude.sh; rc=$?; rm -f /tmp/i-claude.sh
      cur=$(readlink -f ~/.local/bin/claude); for v in ~/.local/share/claude/versions/*; do [ "$v" = "$cur" ] || rm -rf "$v"; done; exit $rc' ;;
    agy)    step "Antigravity CLI (agy)"; as_user 'rm -f ~/.local/bin/agy; curl -fsSL https://antigravity.google/cli/install.sh -o /tmp/i-agy.sh && bash /tmp/i-agy.sh; rc=$?; rm -f /tmp/i-agy.sh; exit $rc' ;;
    omp)    step "oh-my-pi (omp)"; as_user 'curl -fsSL https://omp.sh/install -o /tmp/i-omp.sh && sh /tmp/i-omp.sh; rc=$?; rm -f /tmp/i-omp.sh; exit $rc' ;;
    codex)  : ;;  # đã cài qua npm ở trên
    *) warn "Không biết cách cài CLI: $cli" ;;
  esac
done

# -----------------------------------------------------------------------------
step "Dotfiles + ngữ cảnh cho AI agent"
install_tree "$OVERLAY/home" "$UHOME"
# File hướng dẫn chung cho mọi agent (bản copy để agent có thể tự ghi chú thêm)
for f in .claude/CLAUDE.md .codex/AGENTS.md .gemini/GEMINI.md .omp/agent/AGENTS.md; do
  install -D -m 644 "$OVERLAY/rootfs/usr/share/xpath/AI-CONTEXT.md" "$UHOME/$f"
done
as_user 'mkdir -p ~/Desktop ~/Documents ~/Downloads ~/Pictures ~/Projects ~/.local/state/xpath'
# Keyring "login" không mật khẩu (dạng text): autologin không mở khoá được keyring có mật
# khẩu nên app (Wi-Fi, Zed, Telegram…) sẽ bật hộp thoại "tạo keyring mới". USB cứu hộ: không hỏi.
install -d -m 700 "$UHOME/.local/share/keyrings"
cat > "$UHOME/.local/share/keyrings/login.keyring" <<'EOF'
[keyring]
display-name=login
ctime=0
mtime=0
lock-on-idle=false
lock-after=false
EOF
printf 'login' > "$UHOME/.local/share/keyrings/default"
chmod 600 "$UHOME/.local/share/keyrings/login.keyring" "$UHOME/.local/share/keyrings/default"
# Dọn cache tải về của các installer
rm -rf "$UHOME"/.cache/* "$UHOME"/.claude/downloads "$UHOME"/.npm/_cacache "$UHOME"/.cache/antigravity/staging
chown -R "$LIVE_USER:$LIVE_USER" "$UHOME"
chmod 750 "$UHOME"

# -----------------------------------------------------------------------------
step "Kiểm tra công cụ bắt buộc + ghi bảng phiên bản"
need=(zed uv node npm)
for cli in $AI_CLIS; do need+=("$cli"); done
declare -A cmd=(
  [zed]='zed --version' [uv]='uv --version' [node]='node --version' [npm]='npm --version'
  [claude]='claude --version' [codex]='codex --version' [agy]='agy --version' [omp]='omp --version'
)
mkdir -p "$SHARE"
{
  echo "# $DISTRO_NAME $DISTRO_VERSION — phiên bản công cụ (build $(date -I))"
  for t in "${need[@]}"; do
    v=$(as_user ". ~/.nvm/nvm.sh >/dev/null 2>&1; ${cmd[$t]:-$t --version} 2>/dev/null | head -n1") \
      || die "Công cụ bắt buộc không chạy được: $t"
    printf '%-10s %s\n' "$t" "$v"
  done
  for t in gnome-shell podman python3 git gh firefox rustdesk; do
    command -v "$t" >/dev/null && printf '%-10s %s\n' "$t" "$("$t" --version 2>/dev/null | head -n1)"
  done
} > "$SHARE/versions.txt"
cat "$SHARE/versions.txt"
