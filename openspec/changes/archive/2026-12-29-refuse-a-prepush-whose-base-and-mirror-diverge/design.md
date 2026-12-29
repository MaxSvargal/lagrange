## Context

See proposal.md, Why. `Gatehouse.Base.mirror/2` resolves the base branch and
its upstream, fetches when the last fetch is stale, and calls `not_behind/6`,
which refuses only a behind base (`testing/FR-1234`). `Gatehouse.Gates` then
runs every step with the mirror ref as the base
(`Gatehouse.Base.with_ref/2`), so a local base ahead of the mirror turns each
diff-judging step (`loop.rehearsal`, `openspec.check`, `affected`) into a
judgement of commits the mirror does not hold.

## Evidence

MEASURED 2026-11-17 on the Mac, trains `land-1117c` and `land-1117d`: local
`main` tracked `origin/main` and was 235 commits ahead; `loop.rehearsal`
demanded rehearsals for about 10 changes and both trains went red after
about 70 minutes. The step run alone used `main` and passed.

## Goals / Non-Goals

**Goals:** the ahead and diverged cases refuse in under 10 s with a message
that names the fix. **Non-goals:** the behind case; choosing the upstream.

## Decisions

- **D1. Ancestry, not a count threshold.** Two `git merge-base
  --is-ancestor` calls and two `git rev-list --count` calls on local refs,
  after the fetch the gate already does. A count threshold would pass 5
  stray commits that still fail a step. *Alternative:* refuse above N
  commits ahead. Rejected: any foreign commit changes what a step judges.
- **D2. The checked-out base is exempt.** When HEAD is the base branch, the
  commits ahead of the mirror are the ones being landed and the mirror is
  the right yardstick. Every other checkout judges a diff that should not
  include them.
- **D3. An escape hatch that speaks.** `GATEHOUSE_MIRROR_AHEAD_OK=1` runs,
  and prints the counts, because the owner may push GitHub only on request
  and hold main ahead on purpose. It is read in `Gatehouse.Gates`, not
  stored in the repository.
- **D4. The message carries the fix.** The upstream that does not match the
  landing remote is the root cause (a local `main` tracking GitHub when
  lanes land on `server`), so the refusal prints `git branch
  --set-upstream-to=<remote>/<branch>`.
- **D5. Enforcement.** `testing/FR-1320/S1` to `S6` run over fixture
  repositories made with `git init` and local bare remotes; S5 counts the
  git calls.

## Reuse record

- `Gatehouse.Base.mirror/2` and `not_behind/6`: adopted; the ancestry check
  sits beside `not_behind/6`.
- `testing/FR-1316` refresh: complementary; it fixes behind, this rule
  refuses ahead.
- `testing/FR-1234` fetch and age rule: adopted unchanged.

## Risks / Trade-offs

- [A repository that lands from a long-lived ahead main] D2 and D3 cover the
  checked-out base and the explicit setting.
- [A false refusal when HEAD is a lane based on an ahead main] The message
  names the fix; the cost is 10 s, against 70 minutes today.

## Migration Plan

None. Roll back with `GATEHOUSE_MIRROR_AHEAD_OK=1` in the host's prepush
environment.
