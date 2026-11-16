## Context

See proposal.md, Why. The steward's checkout is a second working copy of the
repository the owner works in. Every row the loop keeps by `repo_root` is
keyed by the path of the checkout that wrote it; the steward's own pass
(`context/1` in `steward.ex`) already identifies its repository by name for
the policy and the verdict rows.

## Goals / Non-Goals

**Goals:** one pause stops the steward wherever it was typed; the unit does
not start when paused; the slot-node test waits for readiness.

**Non-Goals:** re-keying every hold; changing the digest's content or alert
rule (`coding-loop/FR-368`).

## Decisions

- **D1. The name is the repository's, not the directory's.** The name is the
  base name of the repository's main working tree: the parent of
  `git rev-parse --path-format=absolute --git-common-dir`, falling back to
  `Path.basename(root)` outside git. For a plain checkout it equals
  today's `Path.basename(root)`, so `/var/lib/lagrange/steward/lagrange`
  and the owner's `.../lagrange` both give `lagrange`, and a lane worktree
  of the owner's gives `lagrange` too, not its directory's name. One
  function, in one module, called by `Pause`, `Digest` and the mix task.
  *Alternative:* the origin URL. Rejected: the steward's clone reads the
  host mirror and the owner's reads GitHub, so the URLs differ.
- **D2. A column, not a parse of the path.** `Hold` gains `repo`
  (nullable string). `Pause.pause/3` writes it; `Pause.held/1` and
  `resume/2` match `repo == ^name` or a hold with both columns null (every repository, as today). A hold with a null `repo` and a null
  `repo_root` still means every repository, as today.
  A migration adds the column and backfills `repo` for existing steward
  holds from `Path.basename(repo_root)`. Other targets keep `repo_root`.
- **D3. The digest item is found by name.** Steward digest items are opened
  with `repo_root` set to the repository name, and `Inbox.items/1` returns,
  beside the rows of `root`, the open items of kind `steward` whose
  `repo_root` equals the name of `root`. So the person's `inbox` from the
  owner's checkout lists what the steward wrote from its own.
  *Alternative:* a second inbox query for the digest only. Rejected: the
  person reads one list.
- **D4. The check command answers for systemd.** `mix lagrange.loop steward
  --check` exits 0 when the steward is not held, 1 when it is held (it
  prints the hold's `held/1` text), and 255 when it cannot read the holds.
  `ExecCondition` treats 1 to 254 as "do not start, not a failure" and 255
  and above as a failure, so a held steward leaves the unit inactive and a
  broken database shows as a failed unit instead of a silent skip.
  The check connects to the same database the pass does, read-only.
- **D5. The slot-node wait ends on a fact.** `await_started/2` in
  `slot_rpc_test.exs` waits in short slices while the node's port is open
  and fails at once, with what the node printed, if the port exits first.
  It ends on the line `demo started`. The ceiling is the test's own
  ExUnit timeout, not a second fixed time inside it.

## Edge cases

- **A hold written before the migration:** the backfill gives it
  `Path.basename(repo_root)`, the same name D1 gives a plain checkout.
- **Two repositories with one base name:** their steward holds would meet.
  The steward runs one repository per host, and a policy names the
  repository by this same name already; a clash is a policy error.
- **The check cannot reach the database:** exit 255, a failed unit, which
  the dead-man check of `coding-loop/FR-356` sees.
- **A shadow pass:** unchanged; it names the hold and decides as if lifted
  (`coding-loop/FR-497`).

## Open questions

- `pause` (target `all`), `--staging` and `--unprioritized` have the same
  path key. Moving them to the name is the same column and a few lines, but
  it changes what a person typed in a lane worktree stops. The plan leaves
  them out; the pick is to file that as its own change after this lands.

## Risks / Trade-offs

- [A hold that stops more than the person meant] -> the name is the
  repository's, and `status` lists each hold with its name and who set it.
- [The migration runs on a host with steward holds placed] -> the backfill
  is idempotent and runs before the column is read.
