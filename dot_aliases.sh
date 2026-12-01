alias ..="cd .."

# batcat
alias cat="bat"
alias scat="bat --style=plain --paging=never"

# neovim
alias n="nvim"

# clipboard
alias cbi="clip-copy"
if command -v win32yank.exe >/dev/null 2>&1; then
  alias cbo="win32yank.exe -o"
elif [ -n "$WAYLAND_DISPLAY" ] && command -v wl-paste >/dev/null 2>&1; then
  alias cbo="wl-paste --no-newline"
elif command -v xclip >/dev/null 2>&1; then
  alias cbo="xclip -selection clipboard -out"
fi

# fzf
alias nlof="fzf_listoldfiles.sh"
alias fman="compgen -c | fzf | xargs man"
alias v="fd --hidden --type file --exclude .git | fzf-tmux -p --reverse | xargs nvim"

# eza
alias ls="eza --color=always --icons=always"
alias l="eza -la --git --icons=always"

# tree
alias tree="tree -L 3 -a -I '.git' --charset X"
alias dtree="tree -L 3 -a -d -I '.git' --charset X"

# lazygit
alias lg="lazygit"

# zoxide
alias nzo="zoxide_openfiles_nvim.sh"
alias cd="z"

# yazi
alias y="yazi"

#opencode
alias oc="opencode"

meteo() {
  if [ -z "$USER_WEATHER_LOCATION" ]; then
    echo "USER_WEATHER_LOCATION is not set. Set it in the active profile's env.sh"
    return 1
  fi
  curl -s "https://wttr.in/${USER_WEATHER_LOCATION}"
}
