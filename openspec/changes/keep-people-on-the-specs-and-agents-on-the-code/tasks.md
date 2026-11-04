## 1. Approval

- [ ] 1.1 Add `mix gatehouse.openspec.approve` with names, `--ready` and `--commit`, writing through the dialect and refusing an agent actor; verify `verification/FR-1008/S1` to `S4`; oracle: approving before validating approves S2's bad draft.
- [ ] 1.2 Refuse an agent's diff that sets `approved` in the status check; verify `verification/FR-1009/S1`; oracle: reading the actor from the diff's author instead of `GATEHOUSE_ACTOR` passes S1.

## 2. Autonomy

- [ ] 2.1 Report `autonomy:` in the status check and remove it with `--fix`; run `--fix` on this repository's changes; verify `verification/FR-1010/S1`; oracle: a `--fix` that rewrites the whole file reorders S1's lines.

## 3. Text

- [ ] 3.1 {operator: apply the Principle X text from `design.md` under the amendment procedure} Draft the amendment record and its Sync Impact Report next to the principles.
- [ ] 3.2 Update `openspec/config.yaml` (archive belongs to the runner after its finish checks, or a person), `docs/agents/triage-labels.md` (`ready-for-agent` is `status: approved`; `ready-for-human` names an open ask) and `docs/agents/conventions.md` (no `autonomy:`); verify with `rg -n "autonomy|human-authored|human act" openspec/config.yaml docs/agents`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate keep-people-on-the-specs-and-agents-on-the-code --strict`.
