# ~/.zshrc — XPath Rescue (oh-my-zsh + starship)
# -----------------------------------------------------------------------------
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME=""                         # prompt do starship đảm nhiệm
DISABLE_AUTO_UPDATE="true"
DISABLE_UPDATE_PROMPT="true"
DISABLE_MAGIC_FUNCTIONS="true"       # dán URL không bị chậm
COMPLETION_WAITING_DOTS="true"
HIST_STAMPS="yyyy-mm-dd"
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=40

fpath+=("$ZSH/custom/plugins/zsh-completions/src")
plugins=(
  git sudo extract colored-man-pages command-not-found
  fzf-tab zsh-autosuggestions zsh-syntax-highlighting history-substring-search
)
source "$ZSH/oh-my-zsh.sh"

# Lịch sử
HISTSIZE=50000
SAVEHIST=50000
setopt HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS SHARE_HISTORY
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down

# PATH
typeset -U path PATH
path=("$HOME/.local/bin" "$HOME/bin" $path)

# Node.js qua nvm
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && source "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && source "$NVM_DIR/bash_completion"

# Công cụ
export EDITOR=micro VISUAL=micro
export BAT_THEME="Dracula"
export MANPAGER="sh -c 'col -bx | batcat -l man -p'"
export MANROFFOPT="-c"
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
command -v fzf >/dev/null && source <(fzf --zsh)
# Console tty (TERM=linux) không có Nerd Font -> prompt đơn giản thay cho starship
if [[ $TERM == linux ]]; then
  PROMPT='%F{magenta}%n@%m%f %F{blue}%~%f %(?.%F{green}.%F{red})%#%f '
elif command -v starship >/dev/null; then
  eval "$(starship init zsh)"
fi

# fzf-tab: xem trước thư mục khi Tab
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always --icons=always $realpath'

# Alias
alias ls='eza --icons=auto --group-directories-first'
alias ll='eza -lh --icons=auto --group-directories-first --git'
alias la='eza -lah --icons=auto --group-directories-first --git'
alias lt='eza --tree --level=2 --icons=auto'
# Console tty không có Nerd Font -> bỏ icon của eza
[[ $TERM == linux ]] && export EZA_ICONS_AUTO=0 && alias ls='eza --group-directories-first' ll='eza -lh --group-directories-first --git' la='eza -lah --group-directories-first --git' lt='eza --tree --level=2'
alias bat='batcat'
alias disks='lsblk -o NAME,SIZE,TYPE,FSTYPE,FSVER,LABEL,MOUNTPOINTS,MODEL'
alias ports='sudo ss -tulpn'
alias myip='curl -fsS https://ifconfig.me; echo'
alias update='sudo apt update && sudo apt full-upgrade'
alias ff='fastfetch'

# Chào một lần mỗi phiên boot
if [[ -o interactive ]] && [[ ! -e "${XDG_RUNTIME_DIR:-/tmp}/.xpath-greeted" ]]; then
  : > "${XDG_RUNTIME_DIR:-/tmp}/.xpath-greeted"
  if command -v fastfetch >/dev/null; then
    if [[ $TERM == linux ]]; then fastfetch -c ~/.config/fastfetch/tty.jsonc; else fastfetch; fi
  fi
  print -P "%F{141}➜%f Gõ %Brescue%b để xem bảng tra công cụ cứu hộ, %Bxpath-info%b để xem thông tin bản build.\n"
fi
