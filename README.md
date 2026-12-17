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

### Set up authorized keys
- Add keys for machines you would like SSH access into to the `authorized_keys` file.
- `setup.sh` links that file over `~/.ssh/authorized_keys`, so the file must list every key you want to keep.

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
  Ruby and Node version management.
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
- ruby 3.4
- node (LTS)
- bundler (gem install)
- gem-ctags (via `default-gems`)
- claude-powerline (npm install)

### Claude Code
- `claude/CLAUDE.md`, `claude/settings.json`, `claude/skills` and
  `claude/hooks` are linked into `~/.claude`
- `istatus`, `isend`, `iflag`, and `ilist` are linked into `~/.local/bin`
- the inter-session plugin, used by the hub and istatus skills

### Directly downloaded
- oh-my-zsh
- zsh-syntax-highlighting
- vim config (`buildgroundwork/vim-config`, into `~/.vim`)
- Rails config (`buildgroundwork/rails-config`, into `~/.rails`)
- tpm, the tmux plugin manager

### Config files
- .zshrc
- .gemrc
- .vimrc.local
- .gitconfig (copied, not linked)
- .git-together
- .gitignore_global
- .git-author-template
- .tmux.conf
- .railsrc (from the Rails config)
- the bat config
- `~/.config/tmuxinator`
- the iTerm2 profile
- `~/.ssh/authorized_keys`
- logrotate configurations from `logrotate.d`

### Not installed
`setup.sh` links the `.git-together` configuration and creates the
`.git-author-template` file, but nothing installs `git-together` or `git-author`.
Install `git-together` from [source](https://github.com/kejadlen/git-together).

## Notes

To update iTerm preferences:
```sh
$ defaults export -app iTerm - > iterm/profile.plist
```

## License

Released under the [MIT License](LICENSE).
