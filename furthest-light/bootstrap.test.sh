#!/usr/bin/env bash
# Tests for furthest-light/bootstrap.sh and its settings.overlay.json. The bootstrap
# installs packages and talks to the network, so these cases check what can be
# checked without an instance: the script and overlay parse, the overlay sorts
# every main allow rule as approved or kept off instances, and the bootstrap's functions
# (lifted out and run in a scratch dir) build the instance settings, place
# links and files, refresh the clone, keep the git identity, and set up git
# credentials (against a stub gh).
# Plain bash, no framework, no deps beyond jq and git, a scratch dir per case.
#
# Run: furthest-light/bootstrap.test.sh

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
BOOTSTRAP="$HERE/bootstrap.sh"
MAIN="$REPO/claude/settings.json"
OVERLAY="$HERE/settings.overlay.json"
DIR=""
PASS=0
FAIL=0

setup() { DIR="$(mktemp -d)"; }
teardown() { [[ -n "$DIR" && -d "$DIR" ]] && rm -rf "$DIR"; DIR=""; }
trap teardown EXIT

assert_eq() {
  if [[ "$2" == "$3" ]]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$3" "$2"; fi
}

# function_source <name> -> that function's definition lifted out of the bootstrap.
function_source() { awk -v start="^$1\\\\(\\\\) \\\\{" '$0 ~ start, /^\}/' "$BOOTSTRAP"; }

# commit_in <repo> <message> -> commits an empty change with a throwaway identity.
commit_in() { git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m "$2"; }

test_bootstrap_parses() {
  bash -n "$BOOTSTRAP" 2>/dev/null
  assert_eq "bootstrap.sh parses" "$?" "0"
}

test_bootstrap_names_files_in_its_own_directory_that_exist() {
  local missing="" path
  while IFS= read -r path; do
    [[ -e "$REPO/$path" ]] || missing+="$path "
  done < <(grep -o '\$DIR/furthest-light/[A-Za-z0-9._/-]*' "$BOOTSTRAP" | sed 's|^\$DIR/||')
  assert_eq "bootstrap reads this directory's files by paths that exist" "$missing" ""
  assert_eq "bootstrap reads the overlay from this directory" "$(grep -c '\$DIR/furthest-light/settings.overlay.json' "$BOOTSTRAP")" "1"
}

test_overlay_parses() {
  jq -e . "$OVERLAY" >/dev/null 2>&1
  assert_eq "settings.overlay.json parses" "$?" "0"
}

# instance_settings_from <main json> <overlay json> -> instance_settings' output, compact.
instance_settings_from() {
  printf '%s' "$1" > "$DIR/main.json"
  printf '%s' "$2" > "$DIR/overlay.json"
  (
    eval "$(function_source instance_settings)"
    instance_settings "$DIR/main.json" "$DIR/overlay.json" | jq -c .
  )
}

# repo_instance_settings -> the settings the bootstrap writes from this repo's files.
repo_instance_settings() {
  (
    eval "$(function_source instance_settings)"
    instance_settings "$MAIN" "$OVERLAY"
  )
}

test_instance_settings_allow_only_the_approved_main_rules() {
  setup
  assert_eq "instance_settings keeps approved main rules and adds none main lacks" \
    "$(instance_settings_from '{"permissions":{"allow":["a","b","c"]}}' '{"approvedAllow":["c","a","z"],"dropKeys":[],"settings":{}}' | jq -c .permissions.allow)" \
    '["a","c"]'
  teardown
}

test_instance_settings_keep_the_main_ask_rules_and_hooks() {
  local main='{"permissions":{"allow":[],"ask":["Bash(rm *)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"x"}]}]}}'
  setup
  assert_eq "instance_settings keeps main's ask rules and hooks" \
    "$(instance_settings_from "$main" '{"approvedAllow":[],"dropKeys":[],"settings":{}}' | jq -c '[.permissions.ask, .hooks]')" \
    "$(jq -c '[.permissions.ask, .hooks]' <<<"$main")"
  teardown
}

test_instance_settings_drop_the_listed_keys_and_keep_the_rest() {
  setup
  assert_eq "instance_settings drops listed keys only" \
    "$(instance_settings_from '{"permissions":{"allow":[]},"statusLine":{},"model":"m"}' '{"approvedAllow":[],"dropKeys":["statusLine"],"settings":{}}')" \
    '{"permissions":{"allow":[]},"model":"m"}'
  teardown
}

test_instance_settings_take_the_overlay_settings_over_main() {
  setup
  assert_eq "instance_settings replaces main's value with the overlay's" \
    "$(instance_settings_from '{"permissions":{"allow":[]},"enabledPlugins":{"mac":true,"bus":true}}' '{"approvedAllow":[],"dropKeys":[],"settings":{"enabledPlugins":{"bus":true}}}' | jq -c .enabledPlugins)" \
    '{"bus":true}'
  teardown
}

test_every_main_allow_rule_is_approved_or_kept_off_instances() {
  assert_eq "main allow rules the overlay neither approves nor keeps off instances" \
    "$(jq -c --slurpfile o "$OVERLAY" '.permissions.allow - $o[0].approvedAllow - $o[0].notOnInstances' "$MAIN")" "[]"
}

test_overlay_lists_only_rules_main_has() {
  assert_eq "overlay allow rules main no longer has" \
    "$(jq -c --slurpfile m "$MAIN" '.approvedAllow + .notOnInstances - $m[0].permissions.allow' "$OVERLAY")" "[]"
}

test_overlay_lists_no_rule_as_both() {
  assert_eq "rules both approved and kept off instances" \
    "$(jq -c '[.approvedAllow[] as $r | .notOnInstances[] | select(. == $r)]' "$OVERLAY")" "[]"
}

test_instance_settings_hooks_name_files_the_repo_ships() {
  local missing="" checked=0 command path
  while IFS= read -r command; do
    path="${command%% *}"
    [[ "$path" == "~/.claude/"* ]] || continue
    checked=$((checked + 1))
    [[ -e "$REPO/claude/${path#"~/.claude/"}" ]] || missing+="$path "
  done < <(repo_instance_settings | jq -r '.hooks | .. | .command? // empty')
  assert_eq "instance settings carry hooks" "$([[ "$checked" -gt 0 ]] && echo some || echo none)" "some"
  assert_eq "instance settings hooks name files that exist under claude/" "$missing" ""
}

test_instance_settings_enable_only_the_bus_plugin() {
  assert_eq "instance settings enable the inter-session plugin alone" \
    "$(repo_instance_settings | jq -c .enabledPlugins)" '{"inter-session@inter-session":true}'
}

test_instance_settings_leave_out_the_mac_status_line_and_auto_mode() {
  assert_eq "instance settings drop statusLine and autoMode" \
    "$(repo_instance_settings | jq -c '[has("statusLine"), has("autoMode")]')" "[false,false]"
}

test_instance_settings_allow_no_tmux_or_hub_script_without_asking() {
  assert_eq "instance allow rules that run tmux or the hub scripts" \
    "$(repo_instance_settings | jq -c '[.permissions.allow[] | select(test("tmux|skills/hub/"))]')" "[]"
}

test_place_settings_writes_the_instance_settings() {
  setup
  printf '{"permissions":{"allow":["a","b"]}}' > "$DIR/main.json"
  printf '{"approvedAllow":["a"],"dropKeys":[],"settings":{}}' > "$DIR/overlay.json"
  (
    eval "$(function_source instance_settings)"
    eval "$(function_source place_copy)"
    eval "$(function_source place_settings)"
    place_settings "$DIR/main.json" "$DIR/overlay.json" "$DIR/home-settings.json"
  )
  assert_eq "place_settings writes the generated settings" "$(jq -c . "$DIR/home-settings.json")" '{"permissions":{"allow":["a"]}}'
  teardown
}

test_place_settings_leaves_the_file_alone_without_an_overlay() {
  setup
  printf '{}' > "$DIR/main.json"
  printf 'working\n' > "$DIR/home-settings.json"
  (
    eval "$(function_source instance_settings)"
    eval "$(function_source place_copy)"
    eval "$(function_source place_settings)"
    place_settings "$DIR/main.json" "$DIR/absent.json" "$DIR/home-settings.json"
  )
  assert_eq "place_settings keeps the existing file" "$(cat "$DIR/home-settings.json")" "working"
  teardown
}

test_rtk_installs_only_when_the_branch_ships_its_instructions() {
  setup
  mkdir -p "$DIR/bin" "$DIR/clone/claude"
  printf '#!/bin/bash\necho "$*" >> "%s/curl.log"\n' "$DIR" > "$DIR/bin/curl"
  printf '#!/bin/bash\necho "rtk 0.0.0"\n' > "$DIR/bin/rtk"
  chmod +x "$DIR/bin/curl" "$DIR/bin/rtk"
  (
    PATH="$DIR/bin:$PATH"
    RTK_VERSION="9.9.9"
    RTK_SHA256="0000"
    eval "$(function_source install_rtk)"
    install_rtk "$DIR/clone"
  )
  assert_eq "install_rtk fetches nothing without claude/RTK.md" "$([[ -s "$DIR/curl.log" ]] && echo fetched || echo none)" "none"
  teardown
}

test_rtk_installs_the_statically_linked_build() {
  assert_eq "rtk comes from the musl build, which needs no particular glibc" \
    "$(grep -c 'rtk-aarch64-unknown-linux-musl.tar.gz' "$BOOTSTRAP")" "1"
}

test_install_rtk_fails_when_the_installed_binary_will_not_run() {
  local status
  setup
  mkdir -p "$DIR/bin" "$DIR/clone/claude" "$DIR/home/.local/bin" "$DIR/pkg"
  touch "$DIR/clone/claude/RTK.md"
  printf '#!/bin/bash\nexit 1\n' > "$DIR/pkg/rtk"
  chmod +x "$DIR/pkg/rtk"
  tar -czf "$DIR/rtk.tar.gz" -C "$DIR/pkg" rtk
  cat > "$DIR/bin/curl" <<EOF
#!/bin/bash
while [ \$# -gt 0 ]; do [ "\$1" = -o ] && cp "$DIR/rtk.tar.gz" "\$2"; shift; done
EOF
  chmod +x "$DIR/bin/curl"
  (
    PATH="$DIR/bin:$PATH"
    HOME="$DIR/home"
    RTK_VERSION="9.9.9"
    RTK_SHA256="$(sha256sum "$DIR/rtk.tar.gz" | cut -d' ' -f1)"
    eval "$(function_source install_rtk)"
    install_rtk "$DIR/clone" >/dev/null 2>&1
  )
  status=$?
  assert_eq "install_rtk fails when the binary it installed won't run" "$([[ "$status" -ne 0 ]] && echo failed || echo succeeded)" "failed"
  teardown
}

# bus_plugin_calls <installed_plugins.json contents or ""> -> the claude calls install_bus_plugin made.
bus_plugin_calls() {
  mkdir -p "$DIR/bin" "$DIR/home/.claude/plugins"
  [[ -n "$1" ]] && printf '%s' "$1" > "$DIR/home/.claude/plugins/installed_plugins.json"
  printf '#!/bin/bash\necho "$*" >> "%s/claude.log"\n' "$DIR" > "$DIR/bin/claude"
  chmod +x "$DIR/bin/claude"
  : > "$DIR/claude.log"
  (
    PATH="$DIR/bin:$PATH"
    HOME="$DIR/home"
    eval "$(function_source install_bus_plugin)"
    install_bus_plugin
  )
  paste -sd, "$DIR/claude.log"
}

test_install_bus_plugin_installs_a_missing_plugin() {
  setup
  assert_eq "install_bus_plugin adds the marketplace and installs" "$(bus_plugin_calls "")" \
    "plugin marketplace add https://github.com/yilunzhang/claude-code-inter-session.git,plugin install inter-session@inter-session"
  teardown
}

test_install_bus_plugin_updates_an_installed_plugin() {
  setup
  assert_eq "install_bus_plugin only updates" \
    "$(bus_plugin_calls '{"plugins":{"inter-session@inter-session":[{"installPath":"/x"}]}}')" \
    "plugin update inter-session@inter-session"
  teardown
}

test_instance_hooks_call_no_macos_only_tools() {
  local scripts="" command path
  while IFS= read -r command; do
    path="${command%% *}"
    [[ "$path" == "~/.claude/"* ]] && scripts+="$REPO/claude/${path#"~/.claude/"}"$'\n'
  done < <(repo_instance_settings | jq -r '.hooks | .. | .command? // empty')
  assert_eq "instance hook scripts that call macOS-only tools" \
    "$(sort -u <<<"$scripts" | grep . | xargs grep -lE 'osascript|pbcopy|pbpaste|afplay|terminal-notifier|launchctl' | paste -sd, -)" ""
}

test_rtk_checksum_is_pinned() {
  assert_eq "rtk checksum pinned in the script" "$(grep -cE '^RTK_SHA256="[0-9a-f]{64}"$' "$BOOTSTRAP")" "1"
  assert_eq "rtk checksum not fetched from the release" "$(grep -c 'checksums.txt' "$BOOTSTRAP")" "0"
}

test_apt_waits_for_the_dpkg_lock() {
  local calls waiting
  calls="$(grep -c 'apt-get ' "$BOOTSTRAP")"
  waiting="$(grep 'apt-get ' "$BOOTSTRAP" | grep -c 'DPkg::Lock::Timeout=')"
  assert_eq "every apt-get call waits for the dpkg lock" "$waiting" "$calls"
}

test_place_copy_creates_a_missing_file() {
  setup
  printf 'repo\n' > "$DIR/settings.json"
  (
    eval "$(function_source place_copy)"
    place_copy "$DIR/settings.json" "$DIR/home-settings.json"
  )
  assert_eq "place_copy copies the file" "$(cat "$DIR/home-settings.json")" "repo"
  teardown
}

test_place_copy_replaces_a_link_without_writing_through_it() {
  setup
  printf 'repo\n' > "$DIR/settings.json"
  printf 'linked\n' > "$DIR/linked.json"
  ln -s "$DIR/linked.json" "$DIR/home-settings.json"
  (
    eval "$(function_source place_copy)"
    place_copy "$DIR/settings.json" "$DIR/home-settings.json"
  )
  assert_eq "place_copy leaves the link's target alone" "$(cat "$DIR/linked.json")" "linked"
  assert_eq "place_copy puts a plain file where the link was" "$([[ -L "$DIR/home-settings.json" ]] && echo link || cat "$DIR/home-settings.json")" "repo"
  teardown
}

test_place_copy_keeps_a_changed_file_aside() {
  setup
  printf 'repo\n' > "$DIR/settings.json"
  printf 'changed on the instance\n' > "$DIR/home-settings.json"
  (
    eval "$(function_source place_copy)"
    place_copy "$DIR/settings.json" "$DIR/home-settings.json"
  )
  assert_eq "place_copy copies the file" "$(cat "$DIR/home-settings.json")" "repo"
  assert_eq "place_copy keeps the changed file aside" "$(cat "$DIR"/home-settings.json.orig.*)" "changed on the instance"
  teardown
}

test_place_copy_leaves_the_file_alone_when_the_branch_lacks_the_source() {
  setup
  printf 'working\n' > "$DIR/home-settings.json"
  (
    eval "$(function_source place_copy)"
    place_copy "$DIR/absent.json" "$DIR/home-settings.json"
  )
  assert_eq "place_copy keeps the existing file" "$(cat "$DIR/home-settings.json")" "working"
  assert_eq "place_copy sets nothing aside" "$(ls -d "$DIR"/home-settings.json.orig.* 2>/dev/null | wc -l | tr -d ' ')" "0"
  teardown
}

test_place_copy_sets_nothing_aside_for_an_unchanged_file() {
  setup
  printf 'repo\n' > "$DIR/settings.json"
  printf 'repo\n' > "$DIR/home-settings.json"
  (
    eval "$(function_source place_copy)"
    place_copy "$DIR/settings.json" "$DIR/home-settings.json"
  )
  assert_eq "place_copy sets nothing aside" "$(ls -d "$DIR"/home-settings.json.orig.* 2>/dev/null | wc -l | tr -d ' ')" "0"
  teardown
}

test_place_link_replaces_a_real_directory() {
  setup
  mkdir -p "$DIR/target" "$DIR/home/.claude/skills/synced"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/target" "$DIR/home/.claude/skills"
  )
  assert_eq "place_link leaves a link where the real directory was" "$(readlink "$DIR/home/.claude/skills")" "$DIR/target"
  assert_eq "place_link does not nest a link inside the old directory" "$(ls "$DIR/target")" ""
  assert_eq "place_link keeps the old directory aside" "$(ls -d "$DIR"/home/.claude/skills.orig.* | wc -l | tr -d ' ')" "1"
  teardown
}

test_place_link_replaces_a_real_file() {
  setup
  mkdir -p "$DIR/home/.claude"
  printf 'repo\n' > "$DIR/CLAUDE.md"
  printf 'local\n' > "$DIR/home/.claude/CLAUDE.md"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/CLAUDE.md" "$DIR/home/.claude/CLAUDE.md"
  )
  assert_eq "place_link leaves a link where the real file was" "$(readlink "$DIR/home/.claude/CLAUDE.md")" "$DIR/CLAUDE.md"
  assert_eq "place_link keeps the old file aside" "$(cat "$DIR"/home/.claude/CLAUDE.md.orig.*)" "local"
  teardown
}

test_place_link_replaces_an_existing_link() {
  setup
  mkdir -p "$DIR/old" "$DIR/target" "$DIR/home/.claude"
  ln -s "$DIR/old" "$DIR/home/.claude/skills"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/target" "$DIR/home/.claude/skills"
  )
  assert_eq "place_link repoints an existing link" "$(readlink "$DIR/home/.claude/skills")" "$DIR/target"
  assert_eq "place_link leaves nothing aside for a link" "$(ls -d "$DIR"/home/.claude/skills.orig.* 2>/dev/null | wc -l | tr -d ' ')" "0"
  teardown
}

test_place_link_creates_a_missing_link() {
  setup
  mkdir -p "$DIR/target" "$DIR/home/.claude"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/target" "$DIR/home/.claude/skills"
  )
  assert_eq "place_link creates the link" "$(readlink "$DIR/home/.claude/skills")" "$DIR/target"
  teardown
}

test_place_link_skips_a_source_the_branch_lacks() {
  setup
  mkdir -p "$DIR/home/.claude/agents/mine"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/absent" "$DIR/home/.claude/agents"
  )
  assert_eq "place_link leaves a real directory in place" "$(ls "$DIR/home/.claude/agents")" "mine"
  assert_eq "place_link moves nothing aside" "$(ls -d "$DIR"/home/.claude/agents.orig.* 2>/dev/null | wc -l | tr -d ' ')" "0"
  teardown
}

test_place_link_keeps_a_link_elsewhere_when_the_branch_lacks_the_source() {
  setup
  mkdir -p "$DIR/home/.claude" "$DIR/mine"
  ln -s "$DIR/mine" "$DIR/home/.claude/agents"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/absent" "$DIR/home/.claude/agents"
  )
  assert_eq "place_link leaves a working link to somewhere else" "$(readlink "$DIR/home/.claude/agents")" "$DIR/mine"
  teardown
}

test_place_link_removes_a_link_to_a_source_the_branch_lacks() {
  setup
  mkdir -p "$DIR/home/.claude"
  ln -s "$DIR/absent" "$DIR/home/.claude/agents"
  (
    eval "$(function_source place_link)"
    place_link "$DIR/absent" "$DIR/home/.claude/agents"
  )
  assert_eq "place_link removes the dangling link" "$([[ -L "$DIR/home/.claude/agents" ]] && echo present || echo gone)" "gone"
  teardown
}

test_sync_repo_clones_the_ref() {
  setup
  git init -q -b main "$DIR/work"
  commit_in "$DIR/work" first
  git clone -q --bare "$DIR/work" "$DIR/origin.git"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
  )
  assert_eq "sync_repo clones the ref" "$(git -C "$DIR/clone" rev-parse HEAD)" "$(git -C "$DIR/work" rev-parse HEAD)"
  teardown
}

test_sync_repo_follows_a_force_push() {
  setup
  git init -q -b main "$DIR/work"
  commit_in "$DIR/work" first
  git clone -q --bare "$DIR/work" "$DIR/origin.git"
  git -C "$DIR/work" remote add origin "$DIR/origin.git"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    git -C "$DIR/work" -c user.name=t -c user.email=t@example.invalid commit -q --amend --allow-empty -m rewritten
    git -C "$DIR/work" push -q -f origin main
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  assert_eq "sync_repo moves to the rewritten tip" "$(git -C "$DIR/clone" rev-parse HEAD)" "$(git -C "$DIR/work" rev-parse HEAD)"
  teardown
}

test_sync_repo_switches_to_another_ref() {
  setup
  git init -q -b main "$DIR/work"
  commit_in "$DIR/work" first
  git -C "$DIR/work" checkout -q -b client
  commit_in "$DIR/work" client-only
  git clone -q --bare "$DIR/work" "$DIR/origin.git"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    sync_repo "file://$DIR/origin.git" client "$DIR/clone"
  )
  assert_eq "sync_repo checks out the new ref" "$(git -C "$DIR/clone" rev-parse --abbrev-ref HEAD)" "client"
  assert_eq "sync_repo lands on the new ref's tip" "$(git -C "$DIR/clone" rev-parse HEAD)" "$(git -C "$DIR/work" rev-parse client)"
  teardown
}

test_sync_repo_refuses_a_clone_with_local_edits() {
  local status
  setup
  git init -q -b main "$DIR/work"
  printf 'repo\n' > "$DIR/work/CLAUDE.md"
  git -C "$DIR/work" add CLAUDE.md
  commit_in "$DIR/work" first
  git clone -q --bare "$DIR/work" "$DIR/origin.git"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    printf 'edited by a session\n' > "$DIR/clone/CLAUDE.md"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  status=$?
  assert_eq "sync_repo fails on local edits" "$status" "1"
  assert_eq "sync_repo leaves the edit in place" "$(cat "$DIR/clone/CLAUDE.md")" "edited by a session"
  teardown
}

test_sync_repo_refuses_a_clone_with_untracked_files() {
  local status
  setup
  origin_with_first "$DIR"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    printf 'written by a session\n' > "$DIR/clone/SKILL.md"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  status=$?
  assert_eq "sync_repo fails on untracked files" "$status" "1"
  assert_eq "sync_repo leaves the untracked file in place" "$(cat "$DIR/clone/SKILL.md")" "written by a session"
  teardown
}

# kept_subjects <clone> -> the subjects of the tips sync_repo kept under refs/bootstrap, sorted.
kept_subjects() { git -C "$1" for-each-ref --format='%(subject)' refs/bootstrap | sort | paste -sd, -; }

# origin_with_first <dir> -> a work repo and its bare origin, holding one commit "first" on main.
origin_with_first() {
  git init -q -b main "$1/work"
  commit_in "$1/work" first
  git clone -q --bare "$1/work" "$1/origin.git"
  git -C "$1/work" remote add origin "$1/origin.git"
}

test_sync_repo_keeps_a_commit_made_in_the_clone() {
  local status
  setup
  origin_with_first "$DIR"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    commit_in "$DIR/clone" "made on the instance"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  status=$?
  assert_eq "sync_repo succeeds" "$status" "0"
  assert_eq "sync_repo moves to the fetched tip" "$(git -C "$DIR/clone" log -1 --format=%s)" "first"
  assert_eq "sync_repo keeps the commit under refs/bootstrap" "$(kept_subjects "$DIR/clone")" "made on the instance"
  teardown
}

test_sync_repo_keeps_a_commit_made_on_a_detached_head() {
  setup
  origin_with_first "$DIR"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    git -C "$DIR/clone" checkout -q --detach
    commit_in "$DIR/clone" "detached on the instance"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  assert_eq "sync_repo keeps the detached commit under refs/bootstrap" "$(kept_subjects "$DIR/clone")" "detached on the instance"
  teardown
}

test_sync_repo_follows_a_force_push_another_fetch_already_saw() {
  local status
  setup
  origin_with_first "$DIR"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    git -C "$DIR/work" -c user.name=t -c user.email=t@example.invalid commit -q --amend --allow-empty -m rewritten
    git -C "$DIR/work" push -q -f origin main
    git -C "$DIR/clone" fetch -q origin
    sync_repo "file://$DIR/origin.git" main "$DIR/clone" 2>/dev/null
  )
  status=$?
  assert_eq "sync_repo succeeds" "$status" "0"
  assert_eq "sync_repo moves to the rewritten tip" "$(git -C "$DIR/clone" log -1 --format=%s)" "rewritten"
  assert_eq "sync_repo keeps the old tip under refs/bootstrap" "$(kept_subjects "$DIR/clone")" "first"
  teardown
}

test_sync_repo_keeps_nothing_when_switching_between_pushed_refs() {
  setup
  git init -q -b main "$DIR/work"
  commit_in "$DIR/work" first
  commit_in "$DIR/work" main-only
  git -C "$DIR/work" checkout -q -b client HEAD~1
  commit_in "$DIR/work" client-only
  git clone -q --bare "$DIR/work" "$DIR/origin.git"
  (
    eval "$(function_source sync_repo)"
    sync_repo "file://$DIR/origin.git" main "$DIR/clone"
    sync_repo "file://$DIR/origin.git" client "$DIR/clone" 2>/dev/null
  )
  assert_eq "sync_repo keeps nothing for a tip a remote holds" "$(kept_subjects "$DIR/clone")" ""
  teardown
}

# git_credentials_with <gh auth status exit code> -> the gh calls configure_git_credentials made.
git_credentials_with() {
  mkdir -p "$DIR/bin"
  cat > "$DIR/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >> "$DIR/gh.log"
[ "\$*" = "auth status" ] && exit $1
exit 0
EOF
  chmod +x "$DIR/bin/gh"
  : > "$DIR/gh.log"
  (
    PATH="$DIR/bin:$PATH"
    eval "$(function_source configure_git_credentials)"
    configure_git_credentials
  )
  paste -sd, "$DIR/gh.log"
}

test_configure_git_credentials_sets_up_git_when_gh_is_logged_in() {
  setup
  assert_eq "configure_git_credentials runs gh auth setup-git" "$(git_credentials_with 0)" "auth status,auth setup-git"
  teardown
}

test_configure_git_credentials_skips_setup_when_gh_is_logged_out() {
  setup
  assert_eq "configure_git_credentials leaves git alone" "$(git_credentials_with 1)" "auth status"
  teardown
}

# identity_after <existing name or ""> <GIT_USER_NAME or ""> -> the global user.name set_git_identity leaves.
identity_after() {
  (
    export GIT_CONFIG_GLOBAL="$DIR/gitconfig"
    : > "$GIT_CONFIG_GLOBAL"
    [[ -n "$1" ]] && git config --global user.name "$1"
    if [[ -n "$2" ]]; then export GIT_USER_NAME="$2"; else unset GIT_USER_NAME; fi
    unset GIT_USER_EMAIL
    eval "$(function_source set_git_identity)"
    set_git_identity
    git config --global --get user.name
  )
}

test_set_git_identity_uses_the_placeholder_when_none_is_set() {
  setup
  assert_eq "set_git_identity falls back to the placeholder" "$(identity_after "" "")" "Workstation Remote"
  teardown
}

test_set_git_identity_keeps_an_existing_identity() {
  setup
  assert_eq "set_git_identity keeps the configured name" "$(identity_after "Real Person" "")" "Real Person"
  teardown
}

test_set_git_identity_prefers_the_variable() {
  setup
  assert_eq "set_git_identity takes GIT_USER_NAME over the configured name" "$(identity_after "Real Person" "Given Name")" "Given Name"
  teardown
}

test_bootstrap_parses
test_bootstrap_names_files_in_its_own_directory_that_exist
test_overlay_parses
test_instance_settings_allow_only_the_approved_main_rules
test_instance_settings_keep_the_main_ask_rules_and_hooks
test_instance_settings_drop_the_listed_keys_and_keep_the_rest
test_instance_settings_take_the_overlay_settings_over_main
test_every_main_allow_rule_is_approved_or_kept_off_instances
test_overlay_lists_only_rules_main_has
test_overlay_lists_no_rule_as_both
test_instance_settings_hooks_name_files_the_repo_ships
test_instance_settings_enable_only_the_bus_plugin
test_instance_settings_leave_out_the_mac_status_line_and_auto_mode
test_instance_settings_allow_no_tmux_or_hub_script_without_asking
test_place_settings_writes_the_instance_settings
test_place_settings_leaves_the_file_alone_without_an_overlay
test_instance_hooks_call_no_macos_only_tools
test_rtk_checksum_is_pinned
test_rtk_installs_the_statically_linked_build
test_rtk_installs_only_when_the_branch_ships_its_instructions
test_install_rtk_fails_when_the_installed_binary_will_not_run
test_install_bus_plugin_installs_a_missing_plugin
test_install_bus_plugin_updates_an_installed_plugin
test_apt_waits_for_the_dpkg_lock
test_place_copy_creates_a_missing_file
test_place_copy_replaces_a_link_without_writing_through_it
test_place_copy_keeps_a_changed_file_aside
test_place_copy_leaves_the_file_alone_when_the_branch_lacks_the_source
test_place_copy_sets_nothing_aside_for_an_unchanged_file
test_place_link_replaces_a_real_directory
test_place_link_replaces_a_real_file
test_place_link_replaces_an_existing_link
test_place_link_creates_a_missing_link
test_place_link_skips_a_source_the_branch_lacks
test_place_link_removes_a_link_to_a_source_the_branch_lacks
test_place_link_keeps_a_link_elsewhere_when_the_branch_lacks_the_source
test_sync_repo_clones_the_ref
test_sync_repo_follows_a_force_push
test_sync_repo_switches_to_another_ref
test_sync_repo_refuses_a_clone_with_local_edits
test_sync_repo_refuses_a_clone_with_untracked_files
test_sync_repo_keeps_a_commit_made_in_the_clone
test_sync_repo_keeps_a_commit_made_on_a_detached_head
test_sync_repo_follows_a_force_push_another_fetch_already_saw
test_sync_repo_keeps_nothing_when_switching_between_pushed_refs
test_configure_git_credentials_sets_up_git_when_gh_is_logged_in
test_configure_git_credentials_skips_setup_when_gh_is_logged_out
test_set_git_identity_uses_the_placeholder_when_none_is_set
test_set_git_identity_keeps_an_existing_identity
test_set_git_identity_prefers_the_variable

printf '%d passed, %d failed\n' "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]]
