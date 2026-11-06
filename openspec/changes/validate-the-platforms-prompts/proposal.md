## Why

An audit on 2026-11-05 read every prompt the platform sends to a model or
hands to an agent: the engine's shipped fragments and readers, the
boundary note, the starter's role, the AI chat's system prompt, the
generated `AGENTS.md` text, the Claude plugin's hooks, the shipped
OpenSpec schema and templates, `docs/agents/**` and the loop drafts. Four
defects were fixed in place (a wrong variable value, a re-ask that
contradicted the reply mode, a hook that could not run a package test,
a role prompt with no reply contract). What remains is behaviour or
design:

- Three model readers place the person's own text straight after a label
  (`Sentence:`, `What they asked for:`) with nothing saying it is data,
  and the AI chat puts record passages into its system prompt the same
  way. A sentence that reads like an instruction is read as one.
- The OpenSpec schema every agent writes changes from names
  `mix openspec.ash.verify`, `mix openspec.ash.sync` and
  `mix openspec.hygiene`, which no Lagrange package ships, and promises
  exit codes no Lagrange code returns. Nothing notices when a prompt
  names a task, tool or path that does not exist.
- The generated `AGENTS.md` lists nine of the probe's checks; the probe
  and the wiring check report others.

## What Changes

- **Untrusted text is fenced.** `reader.progress`, `reader.size` and
  `reader.waiting` carry the person's text inside a marked block the
  template states is data, with the block's closing mark escaped in the
  text. The AI chat's passages are framed the same way.
- **A gate keeps prompt-named identifiers real.** A step reads the
  agent-facing text a package ships and fails on a `mix` task with no
  task or alias behind it and on a repository path that does not exist.
- **The shipped schema names what ships.** Its contract text stops naming
  a product's verifier as the platform's.
- **Smaller corrections** listed as tasks: the generated `AGENTS.md`
  check list, the stray spacing in `fragment.resume.out_of_room`.

## Non-Goals

- Moving `reader.progress` and `reader.size` to the product: the approved
  `split-the-core-from-the-agent-studio` keeps every shipped prompt in
  `lagrange_engine`.
- The Russian examples in `reader.progress`:
  `ship-russian-translations-as-a-locale-package` owns them.
- Grading `contract.yaml` the way the schema describes: that is
  verification's (listed in the design, not specified here).
- The OpenSpec skills under `usage-rules/skills/`: another change owns
  their text.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-596`.
- `platform`: adds `platform/FR-213` and `platform/FR-214`.

## Impact

- `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.*.md`
  and their renderers (`Waiting.prompt/2`; Axonn's reader passes `body`).
- `packages/lagrange_ai/priv/templates/chat/chat.ex`; and
  `packages/lagrange_ai/lib/lagrange_ai/knowledge.ex`, deleted (task 2.3).
- `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/**`.
- `packages/gatehouse`: the new step; `Ops.Gates` lists it (task 2.5).
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex`.

## Consumers

- Axonn: its reader renders `reader.progress` and `reader.size` with the
  same assigns; a published prompt version of either keeps its own text
  until republished.
- Products generated with the chat: the next generation picks up the
  framing; an existing app keeps its copy.
