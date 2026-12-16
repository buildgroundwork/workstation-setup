# furthest-light

Setup for running Claude Code pairing sessions on a Linux (Ubuntu, arm64) instance, reached over SSM. This is not
the Mac `setup.sh`: no Homebrew, shell, or editor config.

The name comes from Robert Frost's "Acquainted with the Night" (1928), whose speaker walks out past the last
streetlight and keeps going: sessions that run far from the laptop, on their own, and keep working while it sleeps.

> I have been one acquainted with the night.\
> I have walked out in rain—and back in rain.\
> I have outwalked the furthest city light.
>
> I have looked down the saddest city lane.\
> I have passed by the watchman on his beat\
> And dropped my eyes, unwilling to explain.
>
> I have stood still and stopped the sound of feet\
> When far away an interrupted cry\
> Came over houses from another street,
>
> But not to call me back or say good-bye;\
> And further still at an unearthly height,\
> One luminary clock against the sky
>
> Proclaimed the time was neither wrong nor right.\
> I have been one acquainted with the night.

- `bootstrap.sh` sets up a fresh instance as its normal user (`ubuntu`): packages, `uv`, Claude Code, this repo's
  config, and the inter-session plugin with its bus venv. On a branch that ships `claude/RTK.md` it also installs `rtk`
  (the statically linked musl release, so any glibc works, checked against a SHA-256 pinned in the script; the run
  fails if the installed binary won't start). It is re-runnable. `WORKSTATION_REF` picks the
  branch of this repo to check out (default `main`); a re-run moves the clone to that branch's tip even after a
  force-push. `~/.claude` links into the clone, so editing the global CLAUDE.md or a skill edits the clone: uncommitted
  edits and untracked files stop the run, and a commit the move would leave behind is kept under `refs/bootstrap/<sha>`. Config files the
  branch doesn't ship are not linked or copied, and a link to one is removed (a link pointing elsewhere is left). `GIT_USER_NAME` and `GIT_USER_EMAIL` set the git identity; without them
  an existing identity is kept. If `gh` is logged in, git pushes over HTTPS use its login.
- `settings.overlay.json` says how the instance's `~/.claude/settings.json` differs from the branch's
  `claude/settings.json`, which the bootstrap generates it from. Only the allow rules in `approvedAllow` carry over;
  `notOnInstances` names the rest: macOS paths, Homebrew, and mise, plus `tmux` and the hub scripts, which can run a
  command or type into another session's pane without the ask rules seeing it, so an instance asks before each. `dropKeys` leaves out the status line (its tool isn't
  installed) and `autoMode` (it describes the Mac), and `settings` replaces the Mac's plugins with the bus plugin. The
  ask rules, hooks, and other preferences come from the main settings unchanged. `bootstrap.test.sh` fails when a main
  allow rule is in neither list or a listed rule has left main; until a new rule is sorted, an instance prompts for
  it. A settings file changed on the instance is kept beside the new one as `settings.json.orig.<time>`.
- `bootstrap.test.sh` checks what can be checked without an instance. Run it from the repo root with
  `furthest-light/bootstrap.test.sh`.

Only `rtk` is pinned. The `uv` and Claude Code installers, the inter-session plugin (updated to its latest commit on
each run), and the plugin's Python dependencies are taken as fetched, the same trust the Mac `setup.sh` gives them.

No credentials live in this directory. The bootstrap does not set up Claude or GitHub authentication; those are
supplied separately (log `gh` in before the bootstrap runs so it can wire git to it).
