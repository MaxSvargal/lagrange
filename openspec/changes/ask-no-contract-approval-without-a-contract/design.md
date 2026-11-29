## Context

The coder's handoff comes from `Handoff.build/5` and `Handoff.brief/3` (`packages/lagrange_loop/lib/lagrange/loop/handoff.ex`). A coder's note becomes an ask in `park_kept/6` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2585`). Neither knows whether `openspec/changes/CHANGE/contract.yaml` exists; `Tasks.contract/2` reads it only for scenarios.

## Decisions

- **D1. One fact, `Tasks.contract_state/2`.** Returns `:present`, `:none` or `:none_skip_specs`, from the file and the change's `.openspec.yaml` `skip_specs`. The brief and the check both read it.
- **D2. The check runs before the park.** A refused ask returns the run to the coder as an in-turn correction with the reason, as the gaming refusal does (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2051`); it opens no item and no orchestrator answer is spent.
- **D3. The match is narrow.** An ask is a contract-approval ask when it names `contract` and one of `approve`, `reapprove`, `approval`, `amend`. The refusal is limited to contractless changes, so a false match costs one coder correction, not a stuck run.
- **D4. Resources.** A change with a contract that declares no resources is still "present"; only a change with no contract and no resources is refused.

## Risks

A coder that rewords the ask may slip past the match; the brief line of FR-750 is the main defence and the refusal is the backstop.
