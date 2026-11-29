## Why

The owner asked (translated) to port the orchestrator's working memory into
the platform so that every orchestrator inherits it, and to keep only what
matters. Most of that memory teaches; it goes into the orchestrator skill
through `teach-orchestrators-the-platform-lessons`. Four of its rules are
ones an orchestrator kept relearning although code could hold them. Each
cost hours when one session forgot it:

- A hold placed with no lift condition stays. The skill already says a hold
  without one "is not placed"
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/holds.md:11`),
  yet `pause` takes a hold with only an optional reason
  (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:283`,
  `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:455`). An
  orchestrator's pause placed under high load stood for hours after the
  load fell, because nothing named when to lift it.
- A print-mode agent session is stopped when its background work still runs
  some minutes after its last turn. The loop's settings layer sets the Bash
  timeouts (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:139`) but
  not the client's background wait ceiling, so every brief has to repeat it
  and a lane that missed it ended with no report.
- A plan bridge (a hand step that stands in for missing automation) is
  forgotten once its session ends. The approved plan items take
  `--bridge TEXT` (`openspec/changes/keep-the-orchestrators-plan-in-the-loop/proposal.md:46`)
  but never ask which change retires the bridge, so a bridge outlives the
  change that made it unneeded, or no change is ever written for it.
- Ledger rows of a session that stopped long ago read as a live peer. The
  ledger records who wrote each entry
  (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:5`) and the
  brief prints them (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:243`),
  without the writer's last activity. An orchestrator skipped changes for
  days because another session's old rows looked current, and their work
  stayed unowned.

## What Changes

- **`coding-loop/FR-1896`: an orchestrator's hold names its lift
  condition.** `mix lagrange.loop pause --by orchestrator` refuses unless
  it carries `--lift TEXT` or an `--until-event` of `coding-loop/FR-906`;
  `status` prints the lift text beside each hold.
- **`coding-loop/FR-1897`: a print-mode agent session keeps its background
  work.** The settings layer's `env` sets the client's background wait
  ceiling to off, beside the Bash timeouts, for every session the loop or a
  lane start launches.
- **`coding-loop/FR-1898`: a plan bridge names the change that retires
  it.** `plan add --bridge TEXT` requires `--retired-by CHANGE`, an open
  change of the repository; `plan list` warns on an open bridge whose
  change is archived.
- **`coding-loop/FR-1899`: the orchestrator brief marks silent writers.**
  `brief --orchestrator` prints, for each person and surface with ledger
  entries, the age of their last write, and labels one silent for 24 hours
  `history, not a live peer`.

## Non-Goals

- The lessons that stay teaching text (`teach-orchestrators-the-platform-lessons`).
- Event lift conditions themselves (`lift-a-hold-on-the-event-its-lift-condition-names`,
  `coding-loop/FR-906`, `FR-907`) and plan items (`keep-the-orchestrators-plan-in-the-loop`,
  `coding-loop/FR-876`): this change adds one rule to each, it does not
  build them.
- Holds placed by the person: `pause --by person` keeps an optional reason.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1896` to `coding-loop/FR-1899`.

## Impact

- App: lagrange_loop (the `pause` and `plan add` options, the settings
  layer, the orchestrator brief).
- Code: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex`.
- Operator: an orchestrator's `pause` without `--lift` is refused with the
  flag named; briefs stop repeating the wait ceiling.

## Consumers

- The orchestrator skill, whose holds rule this enforces (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/holds.md`).
  - Cost: one more flag on an orchestrator pause and on a bridge.
  - Escape hatch: `--by person` holds stay free-form.
- Every loop session the runner starts, through the settings layer.
  - Cost: one env key.
  - Escape hatch: a product's own settings may set the key back.
