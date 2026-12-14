# SCR-001: `coding-loop/FR-140` refuses the keys `providers` and `tenant`, `FR-144` counts only Claude skill paths, and a non-goal excludes other CLIs as loop roles

Status: proposed

Recommended: accept; add `providers` and `tenant` to the profile's key list, count a skill rendered in a kind's own format as present, and drop the non-goal on other CLIs.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-140`, `coding-loop/FR-144`, proposal "Non-Goals"
Iterations affected: none; filed before implementation by `schedule-coder-turns-across-credentials` task 1.1
Cost to date on this criterion: $0.00

## Current text

> The profile SHALL hold only the keys `name`, `root`, `database`,
> `service`, `lanes`, `plan`, `weekly_tokens` and `reserve`; the loop
> SHALL refuse to start on a profile holding any other key, naming the
> key and the file.

> A skill SHALL count as present when the worktree holds
> `.claude/skills/<name>/SKILL.md` or a plugin the worktree's project
> settings enable provides it

> - Running a loop role on another agent CLI. The loop runs
>   `:delegated_cli` only (`coding-loop/FR-007`); the skills serve Cursor
>   and other tools in people's and lanes' sessions, not as loop roles.

## Why the loop cannot satisfy it

`coding-loop/FR-184` of the approved change
`schedule-coder-turns-across-credentials` declares providers and the
loop's tenant in the host profile, which FR-140 refuses as unknown keys.
`coding-loop/FR-189` renders a role's skill in each kind's format
(`AGENTS.md` in a `CODEX_HOME`, `.cursor/rules/<name>.mdc`), which
FR-144 does not count as present, so the loop would refuse to start a
`codex_cli` session. The non-goal states the opposite of the newer
change's goal.

## Fault layer

Spec

## Proposed replacement

> The profile SHALL hold only the keys `name`, `root`, `database`,
> `service`, `lanes`, `plan`, `weekly_tokens`, `reserve`, `providers` and
> `tenant`; [...]

> A skill SHALL count as present when the worktree holds
> `.claude/skills/<name>/SKILL.md`, a plugin the worktree's project
> settings enable provides it, or the session's kind rendered it in its
> own format from the one skill source (`coding-loop/FR-189`) [...]

Non-goal removed; replaced by "Running a loop role on another agent CLI
is `schedule-coder-turns-across-credentials`."

## Behavior change?

**YES**

Profiles holding `providers` or `tenant` start instead of being refused.
Every profile valid today stays valid and reads the same.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (`coding-loop/FR-140`, `coding-loop/FR-144`)
- [x] proposal.md (non-goal)
- [x] tests for `coding-loop/FR-140` unknown-key scenario, `coding-loop/FR-144/S2`

## Alternatives considered

- A second profile file for providers. Rejected: FR-140's point is one
  host profile, and accounts are facts of the host (design D1).
- Install every skill as `.claude/skills/` for every kind. Rejected:
  Codex reads none of it (design D2, last row).

## Decision

By:
Date:
Rationale:
