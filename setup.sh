#!/bin/bash

if [[ `uname -m` == 'arm64' ]]; then
  HOMEBREW_DIR="/opt/homebrew"
else
  HOMEBREW_DIR="/usr/local"
fi

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
cd "$DIR"

set -ex

# Homebrew packages
brew bundle
brew services restart postgresql
brew services restart redis
brew services restart logrotate

# Install oh my zsh
if [ ! -d ~/.oh-my-zsh ]; then
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi

if [ ! -d ~/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting ]; then
    git clone https://github.com/zsh-users/zsh-syntax-highlighting.git ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-syntax-highlighting
fi

# scripts
ln -sf $DIR/update.sh $HOMEBREW_DIR/bin/workstation-update
ln -sf $DIR/tmuxinator/mux $HOMEBREW_DIR/bin/mux

# mise is the standalone copy ode-laptop installs, not Homebrew's, so
# brew bundle never updates it
mise self-update -y --no-plugins || echo "WARNING: mise self-update failed" >&2

# node, via mise
mise use --global node@lts
eval "$(mise activate bash --shims)"

# Claude Code status line (installed rather than run through npx, which
# starts a fresh node process on every status line render). It is its own mise
# tool, not a global npm package: a global package lives in one Node version,
# and the mise shim fails in any project whose mise.toml pins another.
mise use --global npm:@owloops/claude-powerline

# vim
if [ ! -d ~/.vim ]; then
    git clone https://github.com/buildgroundwork/vim-config.git ~/.vim
    pushd ~/.vim
    ./install
    popd
fi

pushd ~/.vim
git pull
git submodule update --init
popd

# tmux
export TMUX_PLUGIN_MANAGER_PATH=~/.tmux/plugins/
ln -sf $DIR/tmux.conf ~/.tmux.conf
if [ ! -d ~/.tmux/plugins/tpm ]; then
  git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
fi
~/.tmux/plugins/tpm/bin/install_plugins
~/.tmux/plugins/tpm/bin/update_plugins all

# create directories
mkdir -p ~/workspace

# preserve git author
GIT_USER_EMAIL=$(git config --get --global user.email || true)
GIT_USER_NAME=$(git config --get --global user.name || true)

# dotfiles
ln -sf $DIR/zshrc ~/.zshrc
rm -f ~/.gitconfig
cp -f $DIR/gitconfig ~/.gitconfig
ln -sf $DIR/.gitignore_global ~/.gitignore_global
ln -sf $DIR/vimrc.local ~/.vimrc.local
mkdir -p ~/.claude
ln -sf $DIR/claude/CLAUDE.md ~/.claude/CLAUDE.md
# Personal skills are repo-managed; -n replaces the existing symlink on
# re-runs instead of nesting a link inside it.
ln -sfn $DIR/claude/skills ~/.claude/skills
# Personal hooks (e.g. the sed/cat/head/tail-viewer block), same pattern as skills.
ln -sfn $DIR/claude/hooks ~/.claude/hooks
# Personal agents (e.g. project-map-writer), same pattern as skills.
ln -sfn $DIR/claude/agents ~/.claude/agents
# settings.json is shared config. Settings for one machine (secret-bearing env,
# local autoMode entries) go in the untracked settings.local.json beside it, which
# the tmuxinator claude windows load with --settings. Claude Code exits when a
# --settings file is missing, so every machine gets at least an empty one.
ln -sf $DIR/claude/settings.json ~/.claude/settings.json
[ -f ~/.claude/settings.local.json ] || echo '{}' > ~/.claude/settings.local.json
# RTK: settings.json carries its hook and CLAUDE.md imports RTK.md, so this is
# rtk init -g's result, committed instead of regenerated on every machine.
ln -sf $DIR/claude/RTK.md ~/.claude/RTK.md
mkdir -p ~/Library/Application\ Support/rtk
ln -sf $DIR/rtk/config.toml ~/Library/Application\ Support/rtk/config.toml
# Commands the skills tell every session to run (istatus decide, isend, ...)
mkdir -p ~/.local/bin
for f in $DIR/claude/skills/istatus/scripts/istatus.sh $DIR/claude/skills/hub/scripts/{isend,iflag,ilist}.sh; do
  ln -sf "$f" ~/.local/bin/$(basename "$f" .sh)
done
mkdir -p ~/.config/bat
ln -sf $DIR/batconfig ~/.config/bat/config
ln -sf $DIR/tmuxinator ~/.config

# iTerm2 preferences
for f in $DIR/iterm/*.sh; do
  [ -x "$f" ] && "$f"
done

# restore git author; a machine with none yet is asked for one when a person
# is running this, and otherwise warned, so setup never stops over it
if [ -z "$GIT_USER_NAME" ] && [ -t 0 ]; then
  read -r -p "Git author name: " GIT_USER_NAME
fi
if [ -z "$GIT_USER_EMAIL" ] && [ -t 0 ]; then
  read -r -p "Git author email: " GIT_USER_EMAIL
fi
if [ -n "$GIT_USER_NAME" ] && [ -n "$GIT_USER_EMAIL" ]; then
  git config --global user.name "$GIT_USER_NAME"
  git config --global user.email "$GIT_USER_EMAIL"
else
  echo "WARNING: no global git author set; run git config --global user.name and user.email" >&2
fi

# GitHub credentials (the copied gitconfig has no credential helper)
gh auth status &>/dev/null && gh auth setup-git
gh extension upgrade --all

# Claude Code plugins that the tmux setup depends on (istatus and hub use
# the inter-session message bus)
claude plugin marketplace add https://github.com/yilunzhang/claude-code-inter-session.git
claude plugin install inter-session@inter-session
claude plugin update inter-session@inter-session
INTER_SESSION_DIR=$(jq -r '.plugins["inter-session@inter-session"][0].installPath' ~/.claude/plugins/installed_plugins.json)
# Its scripts re-exec into this venv for their Python deps. Rebuild it when its
# interpreter no longer runs, e.g. after a Homebrew Python upgrade. macOS's own
# python3 is too old for the plugin, so build it from Homebrew's.
INTER_SESSION_VENV=~/.claude/data/inter-session/venv
"$INTER_SESSION_VENV/bin/python" -c '' 2>/dev/null || rm -rf "$INTER_SESSION_VENV"
[ -d "$INTER_SESSION_VENV" ] || $HOMEBREW_DIR/bin/python3 -m venv "$INTER_SESSION_VENV"
"$INTER_SESSION_VENV/bin/pip" install --quiet --upgrade -r "$INTER_SESSION_DIR/skills/inter-session/requirements.txt"
# Start the bus client in every session, not only after /inter-session runs.
# This edits the installed copy, so it has to be redone after every update.
"$INTER_SESSION_VENV/bin/python" "$INTER_SESSION_DIR/skills/inter-session/bin/auto_start.py" --on
# Its options live in claude/settings.json under pluginConfigs.

# logrotate
ln -sf $DIR/logrotate.d/*.conf $HOMEBREW_DIR/etc/logrotate.d/

# Report only: ode-laptop setup would add Volta and a second mise
if command -v ode-laptop >/dev/null; then
  ode-laptop doctor
fi
