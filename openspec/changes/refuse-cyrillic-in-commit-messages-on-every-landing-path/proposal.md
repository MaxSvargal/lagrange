## Why

On 2026-11-26 person commits made by the orchestrator's accept scripts
quoted the owner in Russian. RESHER's `rstrain17` went red on its
`rs-person-check`, and a Lagrange train (`livefix7`) carried 13 such
messages to main, because the Lagrange train path has no message check and
the clones that accept scripts and trains commit in
(`~/loops/lagrange` of dev2 and `~/lanes/lagrange-base` of dev1) had no
`core.hooksPath`, so no `commit-msg` hook ran there. The orchestrator set a
message-only `commit-msg` hook in those clones by hand. This change gives
that stopgap its platform form, and closes the paths that stopgap does not:
a push to a mirror, the loop's own landing, and the person commit helper.

Opened and read on the base `a618f949a`:

- `packages/gatehouse/priv/githooks/commit-msg-text:1` refuses Cyrillic only
  when the checkout's `.gatehouse.exs` says `text: [cyrillic: :forbid]`, and
  only where `core.hooksPath` points at gatehouse's hooks.
- `packages/gatehouse/lib/mix/tasks/gatehouse.githooks.ex:28` installs the
  whole hook directory, whose `pre-push` needs a local prepush pass
  (`testing/FR-940`), which a train or accept clone never has.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml:157`
  installs a `post-receive` hook on the `/srv/git` mirrors and no
  `pre-receive`.
- `packages/lagrange_loop/lib/lagrange/loop/land.ex:37` (`land/5`) rebases,
  grades and merges with no look at a message, and
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:229` (the
  queue's landing) does the same.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:251`
  builds the person commit from the person's name and extra trailers.

## What Changes

- **A mirror pre-receive hook.** The `loop_host` role installs
  `lagrange-msgcheck-pre-receive` as `hooks/pre-receive` on every repository
  mirror it declares. It refuses a push whose new commits
  (`rev-list NEW --not --all`) hold Cyrillic in a message, whatever the
  product's text settings. History a mirror already holds passes.
- **`mix gatehouse.githooks --only commit-msg`.** It points
  `core.hooksPath` at a directory that holds the `commit-msg` hook alone, so
  a train or accept clone gets the language check without the `pre-push`.
- **A message check in the landing paths.** `Gatehouse.MessageCheck` judges
  the messages of a git range. The loop's `Lagrange.Loop.Land.land/5` and the
  land queue's landing judge `base..HEAD` before the finish gate, and
  `Approve.approve/3` refuses Cyrillic in the person or a trailer before it
  writes a file. Each fails closed and names the sha and the message line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `FR-1424` to `FR-1426`.
- `deployment`: `FR-604`.

## Impact

Packages `gatehouse`, `gatehouse_openspec`, `lagrange_loop` and
`lagrange_host`. The role change lands as code only: a converge of the
`loop_host` role on a host installs the hook, and `mix gatehouse.githooks
--only commit-msg` is run once in each train and accept clone.

## Consumers

- RESHER: gets `packages/gatehouse/priv/githooks/commit-msg` through the
  host role and runs `mix gatehouse.githooks --only commit-msg` in its
  train and accept clones.
- axonn, Reelsberry: the mirror hook applies to their mirrors too, since
  commit messages are English in every product.

Cost: one command per clone for RESHER; for axonn and Reelsberry a push
with a Cyrillic message is refused until reworded.

Escape hatch: `git config --unset core.hooksPath`, and the role's hook
file removed from the mirror.
