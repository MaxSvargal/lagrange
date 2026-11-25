## Context

`declare-the-estate-and-check-every-connection` adds `Gatehouse.Estate`
(the reader and `locate/1`) and a check that reports drift. This change
makes the gates and the loop read the estate, so the fact they act on is
the declared one, not a per-checkout copy: the mirror (failure 5), the
prepush seats (failure 4), the consumer directories (failure 3) and the
loop's environment (failure 7).

Every modified requirement keeps today's behaviour when no estate is found
or the estate does not declare the repository. The estate is optional for
every product.

## Goals / Non-Goals

Goals: one source for "the mirror" in gates, lanes and the ahead item; the
handback and the import find the seat that holds the pass; consumer roots
from the estate; one command for the loop CLI on the host; Lagrange's
`.gatehouse.exs` names no host and no product.

Non-goals: see the proposal.

## Decisions

### D1. The estate's mirror wins over the upstream, when the remote exists

`Gatehouse.Base.mirror/2` resolves `MIRROR_REMOTE/BRANCH` from the estate
before it reads `@{upstream}`. It needs the remote in the checkout; when
the remote is missing it falls back to the upstream and the base line says
why and names `mix lagrange.platform connect`. A remote whose URL differs
from the estate (another user) is still used: the `remote:` row of the
check reports the drift, and refusing here would block a landing over a
user name.

Rejected:
- Rewriting the upstream (`connect` does that once, by the operator's
  hand): a gate that writes `.git/config` is a gate with side effects.
- Fetching the mirror URL directly without a remote: a fetch into
  `FETCH_HEAD` only, so the base commit would not be a ref the operator
  can name in the fix line.
- `handback: [remote:]` as the source (what `coding-loop/FR-595` reads
  today): it is one more per-repository copy, and RESHER has none.

### D2. The handback's host and seats come from the estate; `handback:` overrides

The estate holds the host, the prepush directory and the seat count once.
`handback:` stays for a repository outside the estate or a test seam, and
`handback: false` turns the host half off for a repository whose host
prepush is not wanted.

Rejected:
- Removing `handback:` entirely: tests and repositories outside the estate
  would lose the seam.
- Deriving the seat paths in the role and sending them to the workstation:
  they are already derivable from the estate's `prepush: [dir:, seats:]`.

### D3. The seat is asked for, then searched; not read from a shared store

`lagrange-prepush --checkout` (`deployment/FR-385`) names the seat of a
run. When the host's helper predates it, the import reads every declared
seat clone's `_build/prepush.passed` in one SSH command and takes the one
holding the commit's row and tree.

Rejected:
- Writing the gate ledger to the shared store of `deployment/FR-263`
  (`<mirror_root>/<repo>.passes`): that store holds per-test files written
  through symlinks; the ledger is one appended file per seat that two seats
  would append to at once, and the analysis's failure 4 shows the ledger
  and the store are different things. It would also change what a seat's
  `mix gatehouse.passed` reads.
- Searching only, without `--checkout`: the search reads every seat; the
  answer of the helper is exact and cheaper.

### D4. Consumer roots from pins; silence on the host

A repository's consumers are the estate repositories that pin it
(`deployment/FR-491`). On a workstation their directories come from the
pointer (`dirs:`, else `root/NAME`); a missing one is `not checked`, as
today. Under the host copy, a consumer with no checkout on the host is
passed over without a line: it is absent by declaration, not by mistake.

Rejected:
- Keeping `consumer_roots:` in Lagrange: Lagrange names three products.
- Checking consumers over SSH on the host: the check reads proposals, not
  hosts; a network call in `mix gatehouse.openspec.check` is out of scope.

### D5. One environment file per loop repository

The converge writes `/etc/lagrange/loop/<REPO>.env`; the unit reads it by
`EnvironmentFile=` and the wrapper sources it. The unit and the wrapper
cannot disagree because there is one file.

Rejected:
- A wrapper that copies the unit's `Environment=` lines with
  `systemctl show`: it needs systemd privileges and parses unit output.
- A login profile for the loop owner: an SSH command with arguments does
  not read it, which is failure 7.
- A Mix task that finds the profile by itself
  (`/etc/lagrange/host-converged`): still needs `MIX_ENV` before Mix
  starts, and the right directory.

### D6. Fold in by amendment, not by moving tasks

`import-a-pass-from-its-seat-and-find-the-agent-cli` and
`wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror` are
approved with no task done. This change depends on both and MODIFIES
their requirements (`testing/FR-1285`, `coding-loop/FR-595`); their tasks
run first and stay theirs. An agent does not mark an approved change
superseded; the orchestrator may (Open questions 1).

Rejected: editing their approved specs (not allowed for an agent), and
re-adding their requirements here with new ids (two ids for one
behaviour).

### D7. The header of `verification/FR-058` keeps its U+2014

The main spec's requirement name holds a U+2014 dash. A MODIFIED delta
matches by name, so the delta keeps it; replacing it would make the delta
name a requirement that does not exist. A later archive may rename it
everywhere at once.

### Reuse record

- `Gatehouse.Base.mirror/2` and `refresh/3`
  (`packages/gatehouse/lib/gatehouse/base.ex:134`): extended with the
  estate source; the fetch-age logic is kept.
- `Gatehouse.Handback.Host` (`packages/gatehouse/lib/gatehouse/handback/host.ex`):
  takes its target and seats from the estate.
- `Gatehouse.PassImport` (`packages/gatehouse/lib/gatehouse/pass_import.ex`):
  its tree check is reused for the seat search.
- `Gatehouse.OpenSpec.Consumers`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex`):
  the root list comes from the estate; the path and `Cost:` checks are kept.
- `mix gatehouse.lane.new`
  (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.lane.new.ex`): asks
  `Gatehouse.Base` for the mirror ref.
- `Lagrange.Loop.ServiceUnit`: its environment keys move to the file.
- `lagrange-as` of the `loop_host` role: the wrapper runs through it.
- `LagrangeHost.Platform` check and its host script: one more row.

## Risks / Trade-offs

- **A checkout with a stale estate pointer judges against a wrong
  mirror.** The base line names the source, and the check's `remote:` row
  names the drift.
- **Removing `handback:` and `consumer_roots:` from Lagrange before the
  pointer is set** turns off the host handback and the consumer check on
  that workstation. Task 6.1 runs only after the estate is converged and
  the orchestrator's `mix lagrange.platform check` shows `ok
  upstream:lagrange`.
- **RESHER gets a host handback it never had.** Its prepush on the host is
  already green per the steward's verdicts; `handback: false` opts out.

## Forward review

### Related changes

- `declare-the-estate-and-check-every-connection`: dependency.
- `import-a-pass-from-its-seat-and-find-the-agent-cli`,
  `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`:
  dependencies, amended (D6).
- `stage-a-main-whose-host-prepush-row-is-green`: the staging host stays in
  `.gatehouse.exs` until a later change.
- The sibling pin-raise and forward drafts (`lane/platform-pins-forward-1120`):
  independent; they read `pins` and `forward`, this change reads `remotes`,
  `prepush` and `loop`.

### Options

Two-way door. Each source falls back to today's when the estate is absent;
the `.gatehouse.exs` removal is one commit to revert.

### Load and time budget

The estate read is one file parse, under 10 ms. The seat search adds one
SSH command only when `--checkout` is missing. The wrapper adds the parse
of the host copy, under 50 ms, before `mix` starts.

### Complexity

Seat search O(seats). Consumer roots O(repositories).

### Resource bounds

None new.

### Recursion and re-entry

None.

## Open questions

1. **Supersede the two approved changes instead of amending them?**
   Options: keep them as dependencies, amended (D6); the orchestrator marks
   both superseded and moves their five plus three tasks here.
   Recommendation: keep them as dependencies; they are small and approved,
   and their tasks are the first steps of this change anyway.
2. **`handback: false` or no host half for repositories without
   `prepush`?** Options: a repository the estate declares without
   `prepush` has no host half; or it inherits the host's seats.
   Recommendation: no host half without `prepush: true`, said in the
   output.
3. **Remove `staging: [host:]` here too?** Options: here; in a change after
   `stage-a-main-whose-host-prepush-row-is-green`. Recommendation: later;
   the staging path has its own open change.
4. **Should the wrapper be `lagrange-loop` or `lagrange loop`?** Options:
   one wrapper per tool family; a single `lagrange` dispatcher.
   Recommendation: `lagrange-loop`, matching `lagrange-prepush` and
   `lagrange-as`; a dispatcher is a separate decision.
