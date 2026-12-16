# 🖥️ Workstation Setup
Set up a developer Mac workstation

## Instructions

### Install Homebrew
```sh
$ /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

### Install Claude Code
`setup.sh` runs `claude plugin` commands, so Claude Code must be installed first.

### Authenticate with GitHub
```
$ ssh-keygen
$ pbcopy < ~/.ssh/id_rsa.pub
```
**Add this public key to the GitHub account for the machine.**

### Run this script
```sh
$ git clone git@github.com:buildgroundwork/workstation-setup.git ~/.workstation
$ cd ~/.workstation
$ ./setup.sh
```
`setup.sh` keeps the machine's global git name and email. On a machine with
none, it asks for them when run from a terminal; otherwise it warns and
continues, and you set them with `git config --global`.

### Set up logrotation
- Copy the example configuration from the logrotate.d directory
- Modify for each project you would like logs rotated for

### Set up tmuxinator
- Copy the example configuration from the tmuxinator directory
- Modify for each project
- Add a `tmuxinator start <project>` line for each project to `tmuxinator/mux`
- Run `mux` to start every session and attach

The `workstation` session is always started. Each project's `claude` window
reports its status through the istatus skill (`Ctrl-b A A` for the popup,
`Ctrl-b A S` for the floating status pane; see `tmux.conf`). This needs tmux
3.8 or later.

## What's included?
### Via homebrew
The `Brewfile` installs these; `setup.sh` then restarts the PostgreSQL, Redis,
and logrotate services.
- pure
  Command line prettification for zsh.
- Monaspace font
- iTerm2
- vim
- tmux, tmuxinator
- PostgreSQL (the latest release)
- Redis
- ripgrep
  Fast text search replacement for ack and ag.
- mise
  Version manager for Node and, when a project needs them, other runtimes
  such as Ruby.
- yarn
- git
- wget
- jq
  Command-line JSON processor and pretty-printer.
- gh
- awscli
- bat
- flock, coreutils
  Used by the Claude session tooling and `mux`.
- fzf
  Fast fuzzy find for the command line and vim.
- logrotate
- python, openssl, readline, vips
- the `pivotal/tap` and `elastic/tap` taps

### Via mise
- node (LTS)
- claude-powerline (its own tool, so it works under any project's Node pin)

`setup.sh` does not install Ruby. Install it with mise when a project needs it.

### Claude Code
- `claude/CLAUDE.md`, `claude/settings.json`, `claude/skills` and
  `claude/hooks` are linked into `~/.claude`
- `istatus`, `isend`, `iflag`, and `ilist` are linked into `~/.local/bin`
- the inter-session plugin, used by the hub and istatus skills

Settings that belong to one machine stay out of the repository. Claude Code does
not document a user-level `settings.local.json`, and it reads `autoMode` only
from user settings, managed settings, or `--settings`. Put machine-specific
entries, such as `autoMode.environment` lines naming a local path, in
`~/.claude/settings.local.json` (untracked, and ignored by `.gitignore_global`).
`setup.sh` creates it empty if it is missing, because Claude Code exits when a
`--settings` file does not exist. The `claude` windows in `tmuxinator/` start
Claude Code with `--settings ~/.claude/settings.local.json`, so add that flag to
each project's `claude` window and to any other way you launch it. Arrays from
that file add to the ones in `settings.json`.

### Directly downloaded
- oh-my-zsh
- zsh-syntax-highlighting
- vim config (`buildgroundwork/vim-config`, into `~/.vim`)
- tpm, the tmux plugin manager

### Config files
- .zshrc
- .vimrc.local
- .gitconfig (copied, not linked)
- .gitignore_global
- .tmux.conf
- the bat config
- `~/.config/tmuxinator`
- the iTerm2 profile
- logrotate configurations from `logrotate.d`

## Linux instances

`furthest-light/` sets up a Linux (Ubuntu, arm64) instance to run Claude Code
sessions with this repo's Claude config; see `furthest-light/README.md`.

## Notes

To update iTerm preferences:
```sh
$ defaults export -app iTerm - > iterm/profile.plist
```

## License

Released under the [MIT License](LICENSE).
