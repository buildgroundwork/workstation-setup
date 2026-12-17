# pr-ownership on GitLab

`SKILL.md` states the policy in GitHub terms. The policy is host-neutral; this
file maps each GitHub mechanism in "When is a PR ready to merge" to its GitLab
counterpart. On GitLab a pull request is a **merge request (MR)**, and the CLI is
`glab mr`. The API addresses an MR by its project-scoped `iid`, not its global `id`.

This file is provisional. Its claims come from the pages listed under "Sources" at the
end, and none was run against a live GitLab instance. Where those pages did not settle
a point, the text says "not verified": test it on the instance before relying on it,
and replace the hedge with what you observe. Several settings depend on tier (Free,
Premium, Ultimate) and on the version a self-managed instance runs, so read the
instance's own settings before assuming a rule exists.

## Draft and ready

`glab mr update <iid> --draft` returns an MR to draft, and `glab mr update <iid>
--ready` marks it ready. This replaces `gh pr ready --undo`. `--wip` is an alias for
`--draft`.

## Condition 1: the automated review on the head

The managed Code Review service and its `@claude review` comment are GitHub-only. The
GitLab CI/CD integration (beta, maintained by GitLab) is a pipeline job that runs
Claude when an `@claude` mention triggers it. It is a general agent, and its docs do
not describe a dedicated review that posts findings. So condition 1 means "the
repository's automated review, bound to the head", with the trigger named per repo.
Condition 1 stays required. When the repo runs no automated review, the owner stops
and asks the human, or the repo adds a review job; the MR is not ready without one.
GitLab doesn't tie that review to a commit, but the review runs as a job in a
pipeline, and a pipeline has its own `sha`. Count the review only when the pipeline
that ran it has a `sha` equal to the MR's current head; after any push, trigger it
again on the new head and wait for that verdict. A merged results pipeline runs
against a temporary merge commit, so its `sha` can differ from the head even for a
valid review (not verified here). When the project runs merged results pipelines and
the SHAs differ, stop and ask the human how to bind the review.

## Condition 2: the local review

`/code-review --comment` posts to a GitLab MR through `glab` (Claude Code 2.1.257 or
later), as a **single note**, not inline comments. Pass the MR as its URL or `!123`; a
bare number or branch name counts as an MR only when `origin` is on gitlab.com. Without
`glab` installed, the findings print in the terminal and nothing posts.

Because the findings arrive as one note, a rejection has no thread to reply on, and a
plain note is not a resolvable discussion, so condition 4's count would not see it. So
on GitLab, run `/code-review high --max-findings all` without `--comment`, so every
finding prints in the terminal, and post each finding as its own MR discussion with `glab api`
(`POST /projects/:id/merge_requests/:iid/discussions`; the docs list `body` as the
required parameter). Write each body to a file with the Write tool and pass it as
`-F body=@<file>`, never inline: the text is model-written from an untrusted diff and
can carry shell syntax or a leading `@` (the flag's behavior is not verified here).
Start each body with the line `Local review, head <sha>:`, where
`<sha>` is `git rev-parse HEAD` in the checkout the review ran on. Before reviewing,
check that the working tree is clean and that this SHA equals the MR's head from the
API; push first if it doesn't. Condition 4 identifies the finding discussions by that
line. For a finding on a changed line, pass `position` so the
thread anchors to the diff (the create call accepts it; its required sub-fields are
not verified here). Otherwise put `file:line` on the next line of the body. GitLab
runs quick actions such as `/merge` and `/approve` in notes, and the owner posts these
bodies under its own account, so a line that starts with `/` could run. The review
text comes from a model reading an untrusted diff, so a finding or reply could carry a
bare `/merge` too. The standing rule: in every body the owner posts, replies and notes
included, no line starts with `/` once leading whitespace and any quote or list
marker (`>`, `-`, `*`, or a number and a period) are trimmed. Paraphrase a diff line
that does, and check each body before posting it. Also neutralize `@name` mentions and `#123` or `!123`
references copied from diff text (a decorator, an annotation, an address), which
GitLab turns into notifications and links: paraphrase them, or put the text in a
fence. A code fence is extra protection only after the one-time test
passes (a harmless `/label` inside a fence on a scratch MR; whether quick actions are
ignored in a fence is not verified here). If fences are used, open the fence with more
backticks than any run of backticks in the quoted text, so quoted text can't close it.
A round that finds nothing posts one plain note through `POST /projects/:id/merge_requests/:iid/notes` (not verified
here), `Local review, head <sha>: no findings`, and checks that the note comes back
with `individual_note: true` in the list; the discussions endpoint would make it a
resolvable thread. That note gives the head-binding check below a SHA to compare;
condition 4 exempts it from the reply test. Posting this way
leaves no single note behind. If one was already posted, edit it to start with the
line `Local review, head <sha>: reposted below` and say the findings are reposted as
discussions (`PUT /projects/:id/merge_requests/:iid/notes/:note_id`
with a `body`; the Notes API page says GitLab normalizes bodies on save, removing
quick actions and trailing whitespace, but keep the fence rule anyway, since that page
covers this call and not the discussions endpoint). It counts
in condition 4's unfiltered population, and it is not a finding discussion because it
lacks that line. The principle stays: every finding gets a fix or a reply with a
reason, on a thread. A finding that returns after a rejection is posted as a new
discussion like any other, so every round has a marker note and a thread to count. Its
reply is one line that points at the earlier one (`Declined: same reason as <link to
the earlier discussion>`), unless it returns at a higher severity, which gets a fresh
look and a full reply.

Before marking the MR ready, the owner compares the SHA on the latest round with the
MR's current head. The latest round is whichever carries the newest `created_at` among
the first notes that start with `Local review, head <sha>:`, whether they are finding
discussions or a `no findings` note. Earlier rounds carry older SHAs by design and are
not compared. Whether `/code-review` records the reviewed SHA in its own output is not
verified, which is why the owner writes it into each marker. This check is part of
condition 2; condition 1 has its own head check for the automated review.

The `requires_human_approval` routing object is a GitHub check-run behavior. The
principle carries over: a CI review result is not the local review.

## Condition 3: required checks

Read the authority and don't infer it.

- **Setting:** "Pipelines must succeed" (Settings > Merge requests > Merge checks;
  Free, Premium, Ultimate). It also blocks merging when no pipeline exists. A sibling
  checkbox, "Skipped pipelines are considered successful", changes what a skipped
  pipeline does. `glab api projects/<id>` returns the project, and its
  `only_allow_merge_if_pipeline_succeeds` and `allow_merge_on_skipped_pipeline` fields
  hold the two settings.
- **State:** the MR's `head_pipeline` field is the pipeline on the head commit of the
  source branch. It appears only if the reader can view project pipelines. Right after
  a push it can still show the previous pipeline, so require its `sha` to equal the
  MR's `sha` (both fields not verified here) before reading its jobs, and treat a
  missing or older pipeline as not passed. With merged results pipelines the pipeline's
  `sha` can be a merge commit and won't match; then stop and ask the human how to bind
  the check.
- **When the setting is off.** If "Pipelines must succeed" is off, or the project
  allows merging on a skipped pipeline, the host will not stop a red or missing
  pipeline, so the rules below still apply: a head pipeline whose `sha` matches the
  head, with every required job passed, is required. If the project has no CI, ask the
  human.
- **Read jobs individually.** A job with `allow_failure: true` can fail while the
  pipeline still passes, the counterpart of a non-required GitHub check. The docs say
  the pipeline is successful and shows the failure as a warning; recheck the exact
  wording in the `allow_failure` section of the CI YAML reference before quoting it.
  GitLab has no per-job required list, so the rule is: list the pipeline's jobs
  (`GET /projects/:id/pipelines/:pipeline_id/jobs`, which omits retried jobs by
  default; the example job objects carry `allow_failure`, though the docs don't
  describe the field in an attribute table), require every job without
  `allow_failure: true` to have passed, and tell the human about any
  `allow_failure` job that failed. Trigger jobs for child or multi-project pipelines
  are listed separately, at `.../pipelines/:pipeline_id/trigger_jobs` (the older
  `.../bridges` route is deprecated as of GitLab 19.2), so read those too. A trigger
  job reflects its downstream pipeline's status only when the trigger sets
  `strategy: depend` (not verified here); without it the job succeeds once the
  downstream pipeline exists. Read the downstream pipeline's own status and jobs, or
  report the trigger job to the human instead of counting it as passed. Report any
  job that was skipped, canceled, or manual to the human, whatever its `allow_failure`
  value, instead of treating it as passed. Both lists are paginated, so fetch every page before judging (see
  condition 4).
- `detailed_merge_status` reports `ci_must_pass`, `ci_still_running`, and
  `status_checks_must_pass` (external status checks).

## Condition 4: unaddressed comments

`GET /projects/:id/merge_requests/:iid/discussions` lists the discussions. The list is
paginated (20 items per page by default, 100 at most), so fetch every page before
counting anything: `glab api --paginate`, or `per_page=100` and follow the
`X-Next-Page` header. `glab api --paginate` prints one JSON array per page, so join
them (`jq -s 'add'`; not verified here) before filtering or counting. Each note
carries `resolvable` and `resolved`. The GitHub gate
is a set difference, never a count; the GitLab equivalent has three parts, and all
must hold:

1. **No unresolved resolvable discussion.** Count the whole population unfiltered
   first, plain notes included, because a filtered zero cannot tell "nothing matched"
   from "no surface exists to match against." The list returns plain comments too, as
   entries with `individual_note: true`. It also returns system notes (for example,
   "added 1 commit"), so count the non-system notes (`system` is false on a note;
   not verified here) for that purpose, and leave system notes out of the reply test.
2. **A reply on every finding.** A finding discussion is one whose first note starts
   with `Local review, head <sha>:` (see condition 2), other than a plain note
   (`individual_note: true`) that says `no findings` or `reposted below`; a human
   reviewer's threads don't carry it. Each must hold a later note that is the owner's reply, which opens with
   `Addressed, head <sha>:` and says what changed, or with `Declined:` and the reason.
   Post it with `POST /projects/:id/merge_requests/:iid/discussions/:discussion_id/notes`
   (not verified here); the plain notes endpoint would create a separate note outside
   the thread. The review and the owner often post through the same GitLab account,
   so count replies by that opening and not by author; a follow-up from the reviewer has no such
   opening and is not a reply. Fixups are folded and rebased before every push, so a
   quoted SHA can disappear, and each review round carries its own head SHA. Accept
   any such reply on an earlier round's discussion, and compare against the MR's
   current head only for the latest round (see condition 2). Resolved or not, a
   discussion with no such reply is unaddressed, because an author can resolve a
   thread without answering it.
3. **A reply to every human note.** A reviewer's plain note (`individual_note: true`,
   not a note that starts `Local review, head <sha>:`, not the owner's own reply, not a
   system note) is neither
   resolvable nor a finding discussion, so parts 1 and 2 miss it. For each one, the
   owner posts a later plain note that links it and opens with `Addressed, head
   <sha>:` or `Declined:`, or, when it is unclear whether the note asks for anything,
   asks the human before marking the MR ready.

Before resolving a declined finding, the owner lists it in the MR description under
"Known limits" with the reason, so the rejection stays visible after the thread
collapses. The owner resolves each finding discussion it posted, after posting that
reply, whether it fixed the finding or declined it, and checks part 1 after that step. A
thread a human reviewer opened stays that reviewer's to resolve. The reply is the
evidence that the finding was addressed; the resolved flag only closes the thread.
Resolve with `PUT /projects/:id/merge_requests/:iid/discussions/:discussion_id` and
`resolved=true` (not verified here). When the owner creates each discussion, check
that its `resolvable` is true; if it isn't, stop and tell the human, because part 1
has nothing to count.

The project setting "All threads must be resolved" (Merge checks) enforces part 1
only; its tier and version were not verified. The project's
`only_allow_merge_if_all_discussions_are_resolved` field holds it.

## Condition 5: `main` is an ancestor

`git merge-base --is-ancestor origin/<target> <head>` is plain git and works
unchanged, where `<target>` is the MR's `target_branch` field. The MR head is also
available as `refs/merge-requests/<iid>/head`.

`detailed_merge_status` replaces GitHub's `mergeStateStatus`. `merge_status` is
deprecated since GitLab 15.6. Its values include `mergeable`, `need_rebase`,
`conflict`, `ci_must_pass`, `ci_still_running`, `not_approved`,
`requested_changes`, `discussions_not_resolved`, `draft_status`, `checking`,
`unchecked`, `merge_request_blocked`, `status_checks_must_pass`, and several
policy and path-lock values. As with GitHub, read it directly and don't infer it
from another field.

Linear history comes from the project's merge method: "Fast-forward merge" keeps it
linear and requires a rebase when the branch cannot fast-forward. "Merge commit with
semi-linear history" creates a merge commit but only when a fast-forward is possible.
Only the fast-forward method satisfies the linear-history part of condition 5. On a
project set to semi-linear or plain merge commits, `git merge-base --is-ancestor`
passing is not enough, and the merge method is a decision for the human.

## Condition 6: one approving review on the head

- **Tiers.** On Free, any user with at least the Developer role can approve, and
  approvals are optional: they never block a merge. Required approvals and approval
  rules are Premium and Ultimate. The host enforces this condition only where a
  required-approvals rule is configured. On Free, or on a higher tier with no such
  rule, the team does: read `approved_by` from the approvals endpoint and require one
  approval from someone other than the author before calling the MR ready. The
  endpoint's entries are not documented to carry a commit SHA or a time, and the
  setting that drops approvals on a new commit is Premium and Ultimate only. So on
  Free, treat any push after an approval as invalidating it and ask for a fresh
  approval. Do the same on a higher tier when the project's reset setting is off (read
  `reset_approvals_on_push` once; the field name is not verified here).
- **Reading approvals.** `GET .../merge_requests/:iid/approvals` works on every tier
  (Community Edition returns only `approved`, `approved_by`, `user_can_approve`, and
  `user_has_approved`). `GET .../approval_state` gives rule-level detail on Premium and
  Ultimate.
- **Bot approvals.** The docs define approver eligibility by membership and role and
  do not mention bot users, project access tokens, or service accounts as approvers.
  Whether a bot's approval counts is not verified. Test it on the instance, and don't
  assume the GitHub behavior.
- **Author approval.** On Premium and Ultimate, "Prevent approval by merge request
  creator" is on by default, so the session that opened the MR cannot approve it. On
  Free there is no such setting, so require that the approver is not the MR's author.
  The owner may have opened the MR under the human's own account. If the human is then
  the only available approver, the owner stops and asks for a second approver or a
  separate account, and doesn't count the author's approval.
- **Binding to the head.** GitLab does not tie a review to a commit by itself. Three
  things come close. The "Remove all approvals when commits are added" setting (see
  below; Premium and Ultimate) drops approvals when the head moves. `sha` on the merge
  call (`PUT .../merge`) must match the source branch head, or the call fails with a
  409. The approve call also takes a `sha` that must match the head; what a mismatch
  does is not verified, so test it on the instance. Whoever merges passes `sha` on the
  merge call. Whoever approves passes it on the approve call once that test passes;
  approvals need someone other than the MR's author (see above), so that is a human
  reviewer or a distinct approving account, never the author; if none is available,
  the stop-and-ask rule above applies. An approval given in the web UI carries
  no `sha`, so for those the binding is the reset setting (or the Free-tier rule
  above), and the owner re-reads `approved_by` just before calling the MR ready.

  Conditions 1 and 2 need the reviewed SHA too; condition 2 describes the marker the
  owner writes and the comparison with the MR's current head.

## Settings that change sequencing

Two GitLab settings (Premium and Ultimate) correspond to the GitHub flags:

- "Remove all approvals when commits are added to the source branch" corresponds to
  `dismiss_stale_reviews_on_push`. By default an approval is removed when changes are
  pushed after it.
- "Prevent approvals by users who add commits" is the nearest counterpart of
  `require_last_push_approval`, and it is broader. GitHub's flag stops only the last
  pusher from approving. GitLab's excludes the author and the committer of every
  commit on the MR, and so also excludes whoever rebased it.

Whether a rebase that changes no patch content keeps approvals is not verified. The
docs say GitLab compares each push's patch id with the previous one to decide whether
to reset approvals, which suggests it may, but they don't state it. As on GitHub, if
an MR is approved and behind, ask before rebasing.

## To verify on a live instance

Run these once on a scratch project, then replace each hedge in this file with what you
observe. Until an item is checked, ask the human instead of relying on it in a gate.

The thread items (creating a discussion, the plain note, the reply, resolving, and
`position`) carry the local-review procedure in conditions 2 and 4. If any of them
fails on the instance, don't improvise: stop and ask the human to enter the findings
and replies in the web UI, and run the gate's checks by reading the threads afterward.
The other items can be worked around by asking the human at the point they come up.

- The `position` sub-fields for anchoring a discussion to a diff line.
- `POST .../merge_requests/:iid/notes` creating a plain note that lists with
  `individual_note: true`.
- `PUT .../discussions/:discussion_id` with `resolved=true`, and that a discussion
  created with only `body` is resolvable.
- `POST .../discussions/:discussion_id/notes` adding a reply inside a thread.
- That `glab api --paginate` output joins with `jq -s 'add'` into one list.
- The `system` flag on system notes.
- Quick actions inside a code fence, with a harmless action such as `/label`.
- Whether the approve call rejects a mismatched `sha`.
- Whether a bot, project access token, or service account's approval counts.
- Whether a rebase that changes no patch content keeps approvals, and the name of the
  reset field (`reset_approvals_on_push`).
- `head_pipeline.sha` against the MR's `sha`, and the pipeline `sha` under merged
  results pipelines.
- That a trigger job reflects its downstream pipeline only with `strategy: depend`.
- That job objects carry `allow_failure`, and that the `trigger_jobs` route exists
  where the `bridges` route is deprecated (GitLab 19.2).
- That `glab api -F body=@<file>` posts the file's contents as the body.
- Quick actions behind leading whitespace or a quote or list marker.
- The `allow_failure` pass-with-warning wording, and the tier and version of "All
  threads must be resolved".

## Sources

- glab `mr update` (the `--draft`, `--ready`, and `--wip` flags):
  docs.gitlab.com/cli/mr/update/
- glab `api` (`--paginate`, the `:id` placeholder): docs.gitlab.com/cli/api/
- Claude Code local review (`--comment` on GitLab, the 2.1.257 minimum, the MR target
  forms): code.claude.com/docs/en/code-review-local
- Claude Code managed review (GitHub-only): code.claude.com/docs/en/code-review
- Claude Code GitLab CI/CD integration: code.claude.com/docs/en/gitlab-ci-cd
- Merge request API (`head_pipeline`, `detailed_merge_status`, `iid`, the merge
  call's `sha`): docs.gitlab.com/api/merge_requests/
- Discussions API (create, list, `individual_note`): docs.gitlab.com/api/discussions/
- Notes API (editing a note): docs.gitlab.com/api/notes/
- Resolving threads: docs.gitlab.com/user/discussions/
- Projects API (the merge-check setting fields): docs.gitlab.com/api/projects/
- Jobs API (`/jobs`, `/trigger_jobs`, the `bridges` deprecation, `allow_failure`):
  docs.gitlab.com/api/jobs/
- REST pagination (page size, `X-Next-Page`): docs.gitlab.com/api/rest/
- Approvals API: docs.gitlab.com/api/merge_request_approvals/
- Approval rules and settings: docs.gitlab.com/user/project/merge_requests/approvals/
- Merge methods: docs.gitlab.com/user/project/merge_requests/methods/
- Pipelines must succeed: docs.gitlab.com/user/project/merge_requests/auto_merge/
