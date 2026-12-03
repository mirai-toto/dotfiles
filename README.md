# dotfiles

Personal development environment for WSL2 (Ubuntu), managed with [chezmoi](https://chezmoi.io) and [Homebrew](https://brew.sh).

This repo sets up:

- 📦 **Dependencies** — CLI tools via Homebrew (`Brewfile`) and Cargo (`CargoPackages`)
- 🐚 **Zsh** — zinit + powerlevel10k, aliases, key bindings
- 🖥️ **Tmux** — full config split across focused files + plugins
- 📝 **Neovim** — LazyVim-based editor config
- 🔧 **Local bin scripts** — productivity scripts deployed to `~/.local/bin/`

> Setting up a fresh Linux machine? Use [linux-setup](https://github.com/mirai-toto/linux-setup) — it handles distro dependencies, Rust, npm globals, WSL configuration, and calls this repo's `install.sh` automatically.

---

## ⚠️ After install

Install any private dotfiles profiles you use after setting up the public tools. This repository does not select their names, secrets, or Git identities.

---

## 🚀 Usage

### First install

Clone anywhere you like, then run `install.sh`:

```bash
git clone https://github.com/mirai-toto/dotfiles.git
cd dotfiles
./install.sh
```

`install.sh` does the following:

1. Installs Homebrew if not already present
2. Installs all packages from `Brewfile`
3. Ensures a stable Rust toolchain is available and installs packages from `CargoPackages` with Cargo
4. Applies dotfiles with chezmoi
5. Changes the default shell to Homebrew's zsh
6. Clones TPM (tmux plugin manager)
7. Installs Flutter to `~/.local/share/flutter`
8. Installs the shared OpenCode plugins (Skills and GitLab Pipelines)

After install, restart your terminal or run `exec zsh`. Tmux plugins install automatically on first launch.

Every Zsh process sources readable `env.sh` files recursively under `~/.secrets/` from `~/.zshenv`; exported variables from every profile are available in all shells, including non-interactive ones. Keep each credential in its appropriate private profile even though runtime loading is not profile-scoped. Interactive shells also source readable `*.zsh` hooks in `~/.config/dotfiles/private-shell.d/` in filename order.

### Keeping up to date

Apply the current checkout (repo → machine, without pulling, pushing, or installing packages):

```bash
./apply.sh
```

### Publishing changes

Capture edited live files and publish them (machine → repo):

```bash
./publish.sh                        # re-add all changed managed files
./publish.sh ~/.zshrc               # re-add a specific file
./publish.sh ~/.config/tmux/tmux.conf
```

`./publish.sh` captures and commits managed changes, pulls with rebase, then pushes without prompting or force-pushing. It pulls even when there are no local changes; capturing first prevents a pull from making stale live files look like new edits. It does not stage or stash unrelated repository files. Existing staged changes or unpushed commits block publishing; pull conflicts, dirty unrelated files, and push failures stop the command. Resolve any interrupted rebase and publish the pending commit manually before retrying. To fetch updates without publishing live files, run `git pull --ff-only` yourself before `./apply.sh`.

To sync this repository and all registered private dotfiles profiles from anywhere, use the installed `dotfiles-sync` command:

```bash
dotfiles-sync          # full cycle: publish all repos, then apply all repos
dotfiles-sync publish  # capture, commit, pull with rebase, and push each repo
dotfiles-sync apply    # deploy each current checkout locally (no Git operations)
```

Each private installer registers its checkout as a symlink under `~/.config/dotfiles/profiles.d/` (for example, `foo -> /path/to/foo-repo`). The wrapper scans those symlinks and runs each repo's `publish.sh` or `apply.sh`. It does not depend on memo shortcuts or chezmoi profile configs. Each `publish.sh` stages only chezmoi-managed files, including private memo files. Failures stop the command, so earlier repos may already have been pushed when a later repo fails. Update all registered repos together before deploying the new wrapper; `save` and `save.sh` have been replaced by `publish` and `publish.sh`.

With no arguments, `dotfiles-sync` **commits and pushes** managed changes in all
registered repos before applying any of them. A failed publish prevents the
entire apply phase; earlier repos may already have been published. Required
scripts are checked before the first publish. Explicit actions still run only
that phase. Automatic syncing calls the same no-argument full-cycle command.

Every valid `dotfiles-sync` invocation writes its own owner-only
log in `${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-sync/` and prints the log path.
Logs record UTC timestamps, the operating-system user/UID and host, origin
(`manual` by default, `automatic` from `dotfiles-auto-sync`), process IDs, each
invoked repository script, durations in seconds, and success/failure exit codes.
A full cycle has one log with `action=full` and separate publish/apply phase events.
Discovery failures are logged too; a failed repository stops subsequent ones.
Fields are shell-escaped to keep paths and unusual characters unambiguous.

Logs deliberately omit environment dumps, shell tracing, command output, and
managed file contents. The command recorded is `bash /path/to/publish.sh` or
`apply.sh`, not every internal Git/chezmoi command. Normal terminal output is
unchanged; automatic-run output remains available in the systemd journal.
The origin is a caller-supplied label, not an authentication/audit guarantee.
Logs are retained until you remove them; they are cache files, not synced
dotfiles. SIGINT/SIGTERM are logged when handled; abrupt process termination
(such as SIGKILL or power loss) can leave a log without a `RUN_END` entry.

Zsh completes `dotfiles-sync` with `publish` and `apply`. An optional systemd user timer can run `publish` followed by `apply` two minutes after the user manager starts and every three hours thereafter. **It is installed but not enabled automatically:** unattended `publish` commits and pushes live changes, so first publish migration commits, verify private profiles in a fresh shell, and check that managed destinations do not overlap. To run at WSL boot rather than only after login, enable user lingering; then enable the timer:

```bash
loginctl enable-linger "$USER"
systemctl --user enable --now dotfiles-auto-sync.timer
systemctl --user list-timers dotfiles-auto-sync.timer
```

The service skips overlapping runs, fails rather than prompting Git for credentials, and stops before `apply` if `publish` fails. Inspect failures with `journalctl --user -u dotfiles-auto-sync.service`; disable it with `systemctl --user disable --now dotfiles-auto-sync.timer`.

After updating all registered repos, deploy the wrapper and service files locally and reload systemd without starting a sync cycle:

```bash
chezmoi apply ~/.local/bin/dotfiles-sync ~/.local/bin/dotfiles-auto-sync \
  ~/.local/share/zsh/site-functions/_dotfiles-sync \
  ~/.config/systemd/user/dotfiles-auto-sync.service \
  ~/.config/systemd/user/dotfiles-auto-sync.timer
systemctl --user daemon-reload
```

Run isolated workflow checks with `bash tests/sync.sh /path/to/personal-dotfiles-private /path/to/work-dotfiles-private`. These tests mock Git and chezmoi; they do not publish or deploy live files.

---

## 📦 Dependencies

Homebrew packages are declared in `Brewfile`; Cargo packages (currently Ortie, the OAuth token helper for Himalaya) are declared in `CargoPackages`, one crate per line. Running `./install.sh` installs both lists; `./apply.sh` only pulls and applies dotfiles and updates OpenCode plugins.

`./install.sh` installs Skills and GitLab Pipelines. `./apply.sh` updates installed OpenCode plugins. Private OpenCode settings belong to their respective private profiles.

**Notable CLI tools:** fzf, fd, bat, ripgrep, eza, zoxide, lazygit, uv, tldr, yazi, age, rbw

---

## 🐚 Zsh

Shell setup using [zinit](https://github.com/zdharma-continuum/zinit) for plugin management and [powerlevel10k](https://github.com/romkatv/powerlevel10k) as the prompt.

Key files:

| File                  | Purpose                          |
| --------------------- | -------------------------------- |
| `~/.zshrc`            | Main shell config, plugins, PATH |
| `~/.aliases.sh`       | All aliases                      |
| `~/.key-bindings.zsh` | Custom key bindings              |
| `~/.p10k.zsh`         | Powerlevel10k prompt config      |

---

## 🖥️ Tmux

Config is split across `~/.config/tmux/conf/`:

| File               | Purpose                           |
| ------------------ | --------------------------------- |
| `plugins.conf`     | Plugin configuration              |
| `options.conf`     | General options                   |
| `keybindings.conf` | Key bindings                      |
| `windows.conf`     | Window/tab behaviour              |
| `tmux_status.conf` | Status bar (catppuccin + modules) |

**🔌 Plugins:** catppuccin theme, tmux-which-key, tmux-weather, tmux-cpu, tmux-battery, tmux-online-status, tmux-sessionx, tmux-continuum, tmux-sensible.

### ⌨️ Key bindings

Prefix: `Ctrl+a`

| Key                | Action                        |
| ------------------ | ----------------------------- |
| `prefix + r`       | Reload config                 |
| `prefix + c`       | New window (current path)     |
| `prefix + \|`      | Split pane horizontally       |
| `prefix + -`       | Split pane vertically         |
| `prefix + h/j/k/l` | Resize pane                   |
| `prefix + m`       | Zoom/unzoom pane              |
| `prefix + v`       | Enter copy mode               |
| `prefix + F`       | Open tmux sessionizer         |
| `prefix + f`       | Run tmux window setup         |
| `prefix + +`       | New named session             |
| `prefix + Space`   | Open which-key menu           |

---

## 📝 Neovim

Based on [LazyVim](https://lazyvim.org). Extras enabled:

- `lazyvim.plugins.extras.coding.mini-surround`
- `lazyvim.plugins.extras.lang.python`
- `lazyvim.plugins.extras.lang.yaml`
- `lazyvim.plugins.extras.lang.json`
- `lazyvim.plugins.extras.util.chezmoi`
- `lazyvim.plugins.extras.editor.claude-code`

Custom plugins live in `~/.config/nvim/lua/plugins/`. Currently: `git.lua` (adds diffview.nvim).

---

## 🔧 Local bin scripts

Scripts deployed to `~/.local/bin/` with execute permissions:

| Script                     | Description                                                  |
| -------------------------- | ------------------------------------------------------------ |
| `tmux_sessionizer.sh`      | Fuzzy-find projects and create/switch tmux sessions          |
| `tmux_setup.sh`            | Ensure a standard set of named windows exist on new sessions |
| `fzf_listoldfiles.sh`      | List recent files and open in Neovim via fzf (`nlof`)        |
| `zoxide_openfiles_nvim.sh` | Find any file via zoxide and open in Neovim (`nzo`)          |
| `glf` / `glab-failed-logs` | Print failed GitLab job traces ([guide](docs/glab-failed-logs/README.md)) |
| `ortie-connect`            | Authorize an Ortie account using the browser redirect URL    |
| `win-notify`               | Send native Windows notifications from WSL without PowerShell modules |

### Windows notifications from WSL

```bash
win-notify "Build finished" "All checks passed."
```

Requires Windows PowerShell (`powershell.exe`) on the WSL PATH and Windows interop enabled. The helper uses Windows' built-in toast API, not BurntToast. On first use it registers **WSL Notifications** under the current Windows user's `HKCU\Software\Classes\AppUserModelId\Dotfiles.WSLNotify` key; no administrator access or Windows-side script installation is needed. Windows notification settings and Do Not Disturb still control delivery. A successful exit means Windows accepted the request, not that a banner was visibly displayed. Notifications have no click action.

Deploy only this command with `chezmoi apply ~/.local/bin/win-notify`. Run isolated checks with `bash tests/win-notify.sh`.

---

## ✉️ Mail (Ortie + Himalaya)

Apply your personal private dotfiles profile to install the mail account configs, then run `ortie-connect` and enter the account name. Sign in through the browser and paste its full redirect URL when prompted. Repeat for each account on a new machine; OAuth tokens stay in the local keyring.

For example, with an account named `main`:

```sh
himalaya envelope list -a main
himalaya message read -a main MESSAGE_ID
```

---

## 🔐 Private dotfiles

This **public `dotfiles`** repository provides shared tooling and contains no secrets. Optional private dotfiles repositories can use the [profile template](https://github.com/mirai-toto/dotfiles-private-template) to manage their own age-encrypted files and shell/Git integrations.

Private profiles must have disjoint managed destinations. Verify their shell hooks and Git includes before enabling unattended `dotfiles-sync publish` or `apply`.

---

## 👤 Git identity

Public Git configuration includes `~/.gitconfig.local` by default, then `~/.gitconfig.work` for repositories under `~/Work/` or `~/.cache/`. Each private repo owns its corresponding Git identity file; Git ignores an include when that file is absent.
