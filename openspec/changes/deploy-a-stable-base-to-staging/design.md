## Context

`review-and-land-a-finished-change` lands each change on the base as one
merge commit after the finish gate. The base is the only integration
branch: work happens on short-lived loop branches and lands there. This
change adds the step after landing: put a stable base on the staging
host, record what went there, and stop when it fails. Production stays a
person's act.

## Decisions

- **Trunk-based, with staging as a ref, not a branch.** The base
  (`verification/FR-1003`, `main` by default) is the only integration
  branch. `refs/deploy/staging` follows it to the last commit that
  shipped; a `develop` or `staging` branch would be a second place to
  merge and a second place to be red. The ref lives under `refs/deploy/`
  so no branch list shows it and no one commits to it.
- **Stable means graded at that exact commit, and quiet.** `prepush` is
  the product's full gate. A landed head was graded by the finish gate
  on its exact tree (`coding-loop/FR-032`) and wrote the verdict to the
  one record keyed by tree hash (`testing/FR-1034`), so a `prepush`
  verdict there is reused; any other head is graded in a scratch
  worktree, never in a person's checkout, and its verdict goes to the
  same record. The quiet window exists
  because landings come in bursts: deploying after each would rebuild
  on the host every few minutes and leave staging mid-cutover while
  people use it. Thirty minutes is a guess, chosen as a short coffee
  break; the metric below decides whether it moves. "At least one
  change landed" stops a deploy loop on an unchanged base. No red base
  and no unlanded revert, because a base that a revert is about to
  change is not the base anyone should test.
- **Build once, over SSH, from a clean tree.** `mix host.deploy` already
  sends the commit to the host and builds it there, refuses a dirty
  tree (`deployment/FR-020`) and keeps the previous release on a failed
  cutover (`deployment/FR-026`). The loop runs it from a scratch
  worktree at the commit, so a person's uncommitted work never ships.
  Alternative: build on the loop's machine and copy the release
  (rejected: it adds a second build path the deploy specs do not cover).
- **Exit codes decide the rollback.** Exit 1 means the cutover failed
  and the previous release still serves, so a rollback would move
  `previous` off the good release; exit 3 means the new release serves
  and a later check failed, which is what `mix host.rollback` is for.
  A failed smoke is the same case as exit 3.
- **The runner deploys by rule; the orchestrator steers around it.**
  The owner's role split of 2026-11-05 gives the staging deploy to the
  runner: deterministic, so it runs with no chat open. The orchestrator
  may call a deploy out of turn (`coding-loop/FR-045/S6`), for example
  to put a fix on staging while a person waits, or pause staging. An
  out-of-turn deploy skips only the quiet window: green `prepush` at the
  exact commit, no hold, no unlanded revert and no landing in progress
  still hold, so a call can make staging fresher but never less stable.
  Alternative: the orchestrator decides every deploy (rejected: a
  deploy would then wait on an open chat).
- **A failure holds staging only, with one question to the
  orchestrator.** Coding and landing go on; only staging deploys stop, as
  a hold (`coding-loop/FR-011`) lifted with `resume --staging`. One item
  per failure, not per watch tick. A staging failure is not on the
  escalation list (staging is not production), so it goes to the
  orchestrator (`coding-loop/FR-054`), which reads the output, files a
  note or a fix, and resumes or escalates; with no chat open the hold
  simply stays and the person's digest counts the item.
- **The record is a moving ref and an annotated tag.** The ref answers
  "what is on staging now"; the tag answers "what was on staging then",
  with the digest a production promotion needs. Tags are pushed only
  with `push: true`, as everything the loop publishes.
- **Production is a person's promotion of the same artifact.** The
  tag's digest is what `release.sh activate SHA DIGEST` checks, so a
  person promoting `staging-2026-11-05-2` gets exactly what staging ran
  or a refusal. Building that command is outside this change.
- **No secrets in the repository.** The loop names a host from the
  product's inventory (`ops/host.exs`); SSH keys and host secrets stay
  where `mix host.deploy` already reads them.

## Reuse record

- `mix host.deploy`, `mix host.rollback`, `mix host.status` and the host
  inventory (`packages/lagrange_host`, `deployment/FR-020`, `FR-026`,
  `FR-077`).
- Recorded landed heads and their tree hashes (`coding-loop/FR-032`),
  the finish gate (`coding-loop/FR-021`), holds and `resume`
  (`coding-loop/FR-011`), `on_wait` (`coding-loop/FR-010`), the scratch
  worktree of the start checks, and `push:`.

## Metrics and removal rules

The quiet window encodes the assumption that landings come in bursts.
Each deploy's run event records the minutes since the previous landing
and whether another landing followed within the window. Over the last
20 staging deploys, if fewer than one in five was followed by a landing
within `quiet_minutes`, halve the window; if more than half were,
double it.

## Risks / Trade-offs

- **Staging changes under a person testing it.** The quiet window and
  the tag say when; a person who needs it fixed sets the hold with
  `pause --staging`. An out-of-turn deploy skips the quiet window, so the
  tag names who called it.
- **A flaky smoke holds staging.** The hold costs only staging
  freshness, and the orchestrator's item carries the output to judge it.
- **The orchestrator lifts a hold too early.** Its `resume --staging`
  is logged by name, the next deploy is still graded on `prepush`, and a
  second failure sets the hold again.

## Enforcement

The stability rule is one function over the run table, the base and the
ref, tested per scenario with a scripted `mix host.deploy`. The deploy
runs as `GATEHOUSE_ACTOR=runner` from a scratch worktree, so the
dirty-tree refusal of `mix host.deploy` holds.

## Implementation decisions (2026-11-06)

- **D1. The deploy runs inside the watch tick, after the start
  decision.** `Lagrange.Loop.Staging.tick/4` runs last in
  `Watch.tick/2`, after loops start and after the idle digest, so a
  slow deploy delays the next read of the base but never a loop's start,
  and a failure's item is counted by the next commit's digest rather
  than sent through `on_wait` (`coding-loop/FR-046/S1`). The commands
  the deploy runs go through one `cmd:` function, which the tests
  script; the default is `System.cmd/3` with the runner's environment.
- **D2. One scratch worktree, `<root>.loop/staging`, moved per deploy.**
  It is reset with `checkout --force` and `clean -fdx` that keeps
  `/deps` and `/_build`: ignored output does not make the tree dirty for
  `deployment/FR-020`, and keeping it saves a full compile per deploy.
  `mix deps.get` runs first; its failure is a failed step with no
  rollback, like exit 1.
- **D3. Exit codes other than 0 and 3 count as exit 1.** Only exit 3
  and a failed smoke leave the new release serving, so only they roll
  back; a refusal before the push (a dirty tree, an unknown host) exits
  1 and leaves staging as it was.
- **D4. The item is keyed by the head.** `staging:<sha>` keeps one item
  per failure; the hold stops further deploys, so no second failure can
  open another until the hold is lifted.
- **D5. `log --staging` is where staging is read.** `mix lagrange.loop
  log` prints one loop's events, and a staging deploy belongs to no
  loop, so its events (`staging_deployed`, `staging_failed`,
  `staging_paused`, `staging_resumed`) are repository events and `log
  --staging` prints them, each naming who acted
  (`coding-loop/FR-046/S3`).

## Open Questions

None.
