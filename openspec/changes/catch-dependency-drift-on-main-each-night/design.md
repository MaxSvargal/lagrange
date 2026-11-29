## Context

See proposal.md, "Why". Today:

- `Gatehouse.DepsAudit.run/1` runs `mix hex.audit` and `mix deps.audit
  --format json` over every tracked `mix.lock`, matches findings against
  `deps.accepted`, and returns `failing` lines; it already reads each
  advisory's `first_patched_versions` and each lock's writer
  (`testing/FR-938`). The `deps.audit` step of prepush calls it.
- `Gatehouse.OpenSpec.LaneNew` opens a lane worktree, `LanePush` pushes a
  lane whose tree has an `ok` precommit verdict to the server, and
  `Lagrange.Loop.Inbox.open/2` opens an item unless one with its key is open.
- The loop host's prepush account runs `lagrange-green` nightly
  (`deployment/FR-295`) from a timer in the `loop_host` role
  (`roles/loop_host/tasks/green_full.yml`), in a seat's clone.

## Goals / Non-Goals

Goals: an advisory or a breaking release on `main` becomes a lane with its
gates before the next working day; a person hears about it only when the
bump is red. Non-goals: proposal.md.

## Decisions

### D1. The report reuses the audit's findings

`Gatehouse.DepsDrift.candidates/1` calls the same parsing `DepsAudit`
uses and keeps the structured finding (package, lock, version, advisory
id, `first_patched_versions`) that `report/5` today renders to a line.
`DepsAudit.report/5` keeps its output; the shared part is a function that
returns the structured findings, and `report/5` renders them. The audit's
strictness is untouched (`testing/FR-297`).

Alternative: parse the `failing` lines back. Rejected: the lines are for
people and change wording.

### D2. Breaking releases from `mix hex.outdated`

`mix hex.outdated` without `--all` lists the direct dependencies with the
current version, the latest and a status; "Update not possible" means the
latest is outside the requirement. Run per audited project (each `mix.exs`
beside a tracked lock). The parser reads the table's rows; a run that
exits non-zero for any reason other than outdated rows fails the task
(`testing/FR-1385/S4`). `mix hex.outdated` exits 1 when anything is
outdated, so the parser, not the exit status, decides.

Alternative: query the hex API directly. Rejected: credentials and rate
limits, and `hex.outdated` already resolves requirements.

### D3. One lane per candidate, named by package and version

The lane name `deps-<package>-<version>` is its idempotency key: the
command lists the server's `lane/deps-*` branches first and skips any it
holds (`coding-loop/FR-804/S3`). A newer advisory for the same package
gives a new version and so a new lane; the older lane is left for the
person or the landing to drop.

The bump: for an advisory, the lock's writer with the package
(`mix deps.update idna`, or the writer `.gatehouse.exs` names), which
moves within the requirements; when the clearing version is outside a
parent's requirement the gates go red and the item says so. For a breaking
release, the requirement in the `mix.exs` that declares the dependency is
rewritten to `~> <major>.<minor>` of the release, then `mix deps.update`.

### D4. Gates and outcome

The lane runs `mix precommit` (its commit hook) and `mix prepush` in the
lane worktree, in the seat that runs the command. Green: `LanePush.push/2`,
a `deps_bump` event with `passed`. Red: push anyway (the branch carries the
work for whoever picks it up), a `deps_bump` event with `failed`, and
`Inbox.open/2` with kind `dependency`, key `deps:<package>:<version>`,
evidence the failing step's log path. The key makes a rerun on the next
night a no-op even if the branch was deleted.

### D5. The timer

A `lagrange-deps-drift.timer` and oneshot service beside
`lagrange-green-full`, same account, one `ExecStart` per prepush repository
(the green-full service's loop over `lagrange_acct_prepush_rows`). 02:00
runs before the 03:00 whole proof, so a bump lane exists before the day's
first lane prepush.

### Enforcement

`deps.audit` stays the gate (`testing/FR-297`): strict on the run that
lands on the base, and, under `testing/FR-1402`, reporting an advisory the
base already holds as a base finding on lane runs. The nightly is enforced by
the role test of `deployment/FR-431` and the timer it installs; the lane's
outcome by `coding-loop/FR-804`'s event and inbox item.

## Reuse record

| Candidate | Found | Adopted |
|---|---|---|
| `Gatehouse.DepsAudit` | both audits, accepted list, writers | yes: findings, structured (D1) |
| `mix hex.outdated` | direct deps vs requirement | yes (D2) |
| `mix deps.update` / lock writers (`testing/FR-938`) | the bump | yes (D3) |
| `Gatehouse.OpenSpec.LaneNew`, `LanePush` | lane worktree and its push | yes (D4) |
| `Lagrange.Loop.Inbox.open/2` | keyed items | yes (D4) |
| `lagrange-green-full` timer (`deployment/FR-295`) | nightly unit per prepush repo | yes, as the template (D5) |
| Dependabot / Renovate | external bots | no: GitHub/GitLab services, credentials, and they do not run our gates |
| `mix hex.audit` alone | retired packages only | no: misses advisories, which `deps.audit` covers |

## Risks / Trade-offs

- [A bump that needs a code change stays red every night] → the inbox
  key keeps one item; the lane branch carries the attempt.
- [Prepush cost each night] → one prepush per new candidate only; an
  existing lane is skipped (D3).
- [`hex.outdated` table format changes] → the parser fails the task with
  the output (D2), and the service's failure shows in the journal.
- [The seat is busy with the whole proof] → 02:00 runs before it; a busy
  seat waits as `lagrange-green` does.

## Migration Plan

Converge the loop host; nothing changes for lanes. Rollback: disable the
timer; delete `lane/deps-*` branches.

## Open Questions

None.
