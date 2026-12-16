#!/bin/bash
# Set up a fresh Ubuntu (arm64) instance to run Claude Code pairing sessions over the
# inter-session bus. Run as the instance's normal user (ubuntu). Not the Mac setup.sh:
# no Homebrew, shell, or editor. Re-runnable.
set -euo pipefail

REPO_URL="https://github.com/buildgroundwork/workstation-setup.git"
DIR="$HOME/.workstation"
RTK_VERSION="1.3.0"
RTK_SHA256="82c3f2e3e60dc11f7e2c55656ca262fd52108ebe521f5cd3cae90c6a17691dc9"
export PATH="$HOME/.local/bin:$PATH"

# sync_repo <url> <ref> <dir> — clone <ref>, or move an existing clone to the
# fetched tip of <ref>, taking a rewritten ref as is rather than merging it.
# ~/.claude links into the clone, so a session that edits its CLAUDE.md or a
# skill edits a file here. Uncommitted edits and untracked files (a new skill,
# say, which a checkout would refuse to overwrite) stop the run, naming them.
# Commits are never lost: a tip the reset would leave behind (HEAD, detached or
# not, and the branch it resets) that the fetched tip lacks and no remote holds
# is kept under refs/bootstrap/<sha>. Guessing "unpushed" from remote refs
# instead goes wrong after a force-push that another fetch has already seen.
sync_repo() {
  local ref sha
  if [ -d "$3/.git" ]; then
    if [ -n "$(git -C "$3" status --porcelain)" ]; then
      echo "bootstrap: $3 has local edits; stash or discard them, or commit and push them, first:" >&2
      git -C "$3" status --short >&2
      return 1
    fi
    git -C "$3" fetch -q origin "$2"
    for ref in HEAD "refs/heads/$2"; do
      sha=$(git -C "$3" rev-parse -q --verify "$ref^{commit}") || continue
      git -C "$3" merge-base --is-ancestor "$sha" FETCH_HEAD && continue
      [ -n "$(git -C "$3" rev-list -n 1 "$sha" --not --remotes)" ] || continue
      git -C "$3" show-ref -q --verify "refs/bootstrap/$sha" && continue
      git -C "$3" update-ref "refs/bootstrap/$sha" "$sha"
      echo "bootstrap: kept $(git -C "$3" log -1 --format='%h %s' "$sha") at refs/bootstrap/$sha" >&2
    done
    git -C "$3" checkout -q -B "$2" FETCH_HEAD
  else
    git clone -q -b "$2" "$1" "$3"
  fi
}

# place_link <source> <link> — point <link> at <source>. A real file or
# directory already at <link> is moved aside, since `ln -sfn` would nest the
# link inside a directory. A source the checked-out branch lacks (some ship
# only on company branches) leaves <link> alone, unless it is a link to that
# source, which would dangle and is removed.
place_link() {
  if [ ! -e "$1" ]; then
    if [ "$(readlink "$2")" = "$1" ]; then rm "$2"; fi
    return 0
  fi
  if [ -e "$2" ] && [ ! -L "$2" ]; then
    mv "$2" "$2.orig.$(date +%s)"
  fi
  ln -sfn "$1" "$2"
}

# place_copy <source> <file> — copy <source> to <file> as a plain file. A link
# at <file> is removed first, so the copy never writes through it into its
# target; a plain file that differs (changed on the instance) is moved aside.
# A source the checked-out branch lacks leaves <file> as it is.
place_copy() {
  if [ ! -e "$1" ]; then
    return 0
  elif [ -L "$2" ]; then
    rm "$2"
  elif [ -e "$2" ] && ! cmp -s "$1" "$2"; then
    mv "$2" "$2.orig.$(date +%s)"
  fi
  cp "$1" "$2"
}

# instance_settings <main settings> <overlay> — the main settings as an instance
# runs them: only the allow rules the overlay approves, without the keys it
# drops, and with its settings over main's. The overlay approves rules rather
# than excluding them, so a rule new to main prompts on an instance until
# someone approves it, instead of arriving unreviewed.
instance_settings() {
  jq --slurpfile overlay "$2" '$overlay[0] as $o
    | .permissions.allow |= map(select(IN($o.approvedAllow[])))
    | delpaths([$o.dropKeys[] | [.]])
    | . + $o.settings' "$1"
}

# place_settings <main settings> <overlay> <file> — write the instance settings
# to <file> as place_copy does. A branch without the overlay leaves <file> alone.
place_settings() {
  [ -e "$2" ] || return 0
  local generated
  generated=$(mktemp)
  instance_settings "$1" "$2" > "$generated"
  place_copy "$generated" "$3"
}

# install_rtk <clone> — install the pinned rtk release, only when the branch
# ships claude/RTK.md: rtk condenses command output, and without RTK.md a
# session doesn't know how to recover what it cut. The musl build is static, so
# it runs on any glibc (the gnu build needs 2.39, newer than Ubuntu 22.04's);
# running the installed binary fails the bootstrap if it still won't start.
install_rtk() {
  [ -e "$1/claude/RTK.md" ] || return 0
  if command -v rtk >/dev/null && [ "$(rtk --version)" = "rtk $RTK_VERSION" ]; then
    return 0
  fi
  local tmp
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/rtk.tar.gz" \
    "https://github.com/rtk-ai/rtk/releases/download/v$RTK_VERSION/rtk-aarch64-unknown-linux-musl.tar.gz"
  echo "$RTK_SHA256  $tmp/rtk.tar.gz" | sha256sum -c -
  tar -xzf "$tmp/rtk.tar.gz" -C "$tmp" rtk
  install -m 755 "$tmp/rtk" "$HOME/.local/bin/rtk"
  "$HOME/.local/bin/rtk" --version
}

# install_bus_plugin — install the inter-session plugin, or update it when it
# is already installed, so a re-run doesn't depend on how a repeated
# `marketplace add` or `install` exits.
install_bus_plugin() {
  if jq -e '.plugins["inter-session@inter-session"]' "$HOME/.claude/plugins/installed_plugins.json" >/dev/null 2>&1; then
    claude plugin update inter-session@inter-session
  else
    claude plugin marketplace add https://github.com/yilunzhang/claude-code-inter-session.git
    claude plugin install inter-session@inter-session
  fi
}

# configure_git_credentials — let git push over HTTPS with gh's login, when gh
# has one; the instance's gitconfig names no credential helper.
configure_git_credentials() {
  if gh auth status >/dev/null 2>&1; then
    gh auth setup-git
  fi
}

# set_git_identity — GIT_USER_NAME and GIT_USER_EMAIL when given, else the
# identity already configured, else a placeholder.
set_git_identity() {
  git config --global user.name "${GIT_USER_NAME:-$(git config --global --get user.name || echo "Workstation Remote")}"
  git config --global user.email "${GIT_USER_EMAIL:-$(git config --global --get user.email || echo "workstation-remote@example.invalid")}"
}

mkdir -p "$HOME/.claude" "$HOME/.local/bin" "$HOME/.config/rtk" "$HOME/workspace"

# On a freshly launched instance, cloud-init and unattended-upgrades hold the
# dpkg lock for a few minutes.
sudo apt-get -o DPkg::Lock::Timeout=600 update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 install -y -q jq tmux git curl unzip gh python3-venv

command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | sh
command -v claude >/dev/null || curl -fsSL https://claude.ai/install.sh | bash

sync_repo "$REPO_URL" "${WORKSTATION_REF:-main}" "$DIR"
install_rtk "$DIR"

place_link "$DIR/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
place_link "$DIR/claude/RTK.md" "$HOME/.claude/RTK.md"
place_link "$DIR/rtk/config.toml" "$HOME/.config/rtk/config.toml"
place_link "$DIR/claude/skills" "$HOME/.claude/skills"
place_link "$DIR/claude/hooks" "$HOME/.claude/hooks"
place_link "$DIR/claude/agents" "$HOME/.claude/agents"
place_settings "$DIR/claude/settings.json" "$DIR/furthest-light/settings.overlay.json" "$HOME/.claude/settings.json"

for f in "$DIR/claude/skills/istatus/scripts/istatus.sh" "$DIR"/claude/skills/hub/scripts/{isend,iflag,ilist}.sh; do
  place_link "$f" "$HOME/.local/bin/$(basename "$f" .sh)"
done

install_bus_plugin
INTER_SESSION_DIR=$(jq -r '.plugins["inter-session@inter-session"][0].installPath' "$HOME/.claude/plugins/installed_plugins.json")
INTER_SESSION_VENV="$HOME/.claude/data/inter-session/venv"
"$INTER_SESSION_VENV/bin/python" -c '' 2>/dev/null || rm -rf "$INTER_SESSION_VENV"
[ -d "$INTER_SESSION_VENV" ] || python3 -m venv "$INTER_SESSION_VENV"
"$INTER_SESSION_VENV/bin/pip" install --quiet --upgrade -r "$INTER_SESSION_DIR/skills/inter-session/requirements.txt"
"$INTER_SESSION_VENV/bin/python" "$INTER_SESSION_DIR/skills/inter-session/bin/auto_start.py" --on

set_git_identity
configure_git_credentials
echo "bootstrap done"
