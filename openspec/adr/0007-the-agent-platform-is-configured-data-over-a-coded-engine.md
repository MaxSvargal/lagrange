# ADR 0007: the agent platform is configured data over a coded engine

- **Status:** proposed
- **Superseded in part by:** [ADR 0008](0008-axonn-is-the-first-customer-of-a-generic-agent-framework.md)
- **Date:** 2026-10-05
- **Produced by:** an explore session; carried out by `observe-agent-runs`,
  `own-the-design-phase-in-one-place`, `plan-the-project-in-the-brief`,
  `show-a-live-plan`, `map-the-agent-system-in-the-admin`,
  `configure-agents-from-the-admin`, `version-agent-prompts`,
  `enforce-reply-shapes-at-the-harness`, `route-and-experiment`,
  `answer-progress-questions-from-the-plan`,
  `let-the-briefer-read-links-and-shape-the-run` and `suggest-next-messages`
- **Applies to:** `Axonn.Agents.*`, `Axonn.Design` (lanes, selection),
  `Lagrange.ModelAccess.Cli.Args`, `apps/axonn_admin`

## Context

The team wants to configure, inspect and experiment with the agent pipeline
from the admin console: models, effort, tools and prompts per agent, which
stages run, and metrics from real runs. As of 2026-10-05:

- The pipeline is a compile-checked list of `%Stage{}` rows
  (`Axonn.Agents.Pipeline`); the real order is briefer, designer, planner,
  coder, verifier, with design lanes fanned out from the briefing, not from
  the designer stage.
- Prompts are `method.md` files compiled by EEx into each role
  (`Axonn.Agents.Roles.Method`), with runtime sections appended by
  `PromptSections`. Lanes have a second prompt system
  (`Axonn.Design.Skills.*`).
- Model, effort ladder and loop bounds are application config; tools are
  `--tools default` under `bypassPermissions` for every role.
- The design phase's state is written by six parties (run, gate, variants,
  reference, CLI processes, sweeps) and owned by none. Two open changes
  (`keep-a-design-run-and-its-lanes-in-step`,
  `finish-the-design-phase-or-say-why`) record nine production defects with
  that one cause.
- Production volume is tens of runs a month (104 CLI launches in 30 days,
  measured 2026-09-21), so online A/B tests detect only large effects.
- The platform holds its own provider keys only; no tenant brings one.

## Decision

**1. The engine is code; what it runs with is data.** Stage order, gates,
hooks, output contracts, tool implementations, the template variables a pass
exposes, hard ceilings, and everything in the sandbox, credential and tenancy
boundaries stay in code. Role profiles (model tier, effort ladder, turns,
tools), prompt text, route- and arm-scoped settings and experiments are
versioned rows. The route table itself, each route's name and starting stage,
is code. Every row has
a shipped default in code, so an empty or unreadable registry runs the
pipeline as it ships.

**2. Orchestration is done by code; models are used for language.** The
design phase gets one owner (an Ash resource with a state machine) that is
the only writer of its gate and its lanes' lifecycle. A model may interpret
a person's sentence or word a reply. It never decides progress, opens or
closes a gate, or spawns lanes.

**3. Configuration resolves in one fixed order, and plan caps clamp last.**
`code default < global < briefer < route < plan < tenant < escalated <
experiment arm < person`, then the attempt ladder, merged field by field, then
clamped by the tenant's plan (maximum tier, maximum effort, budget).
`briefer`, `escalated` and `person` are run-scoped layers the engine writes
for one run. Stage switches, escalation bounds and the `WebFetch` grant are
profile fields resolved in this same order. The resolved result is stamped on each stage as
its manifest, together with the layer that won each field. Roles name tier
aliases, never model ids.

**4. Text an admin can edit is never code.** Prompt templates use Liquid
(`solid`) with strict variables, in the registry and in the release alike:
shipped templates are parsed at compile time, so a broken one still fails the
build, and a shipped version can be exported to the registry without being
translated. EEx is not used for prompts. Every string a model reads is a
prompt subject with a shipped default, except a locked list kept in code: the
boundary note, the reply's keys and JSON schema, and the variables a template
may use. Locked text is shown read-only wherever the prompt is shown, so
nothing the model reads is hidden.

**5. Status comes from the engine; words come from the model.** A plan item
the person sees is bound to an engine node (stage, lane, gate, coder step);
its status is computed from that node. A model writes the item's two voices
(the person's language and the technical detail) and nothing else.

**6. Postgres first; Garage only for an artefact that outgrows it.** Facts,
aggregates and manifests live in Postgres, where a query can filter them and
tenant isolation already holds. A stage's raw stream stays a file on the
host's existing path, derived, redacted and swept as streams are today; a row
points at it. Rendered prompts are not stored at all: they are rebuilt from
the stage's recorded input, and their instruction layers are checked against
the manifest's template digest. An artefact moves to Garage, with its
reference in a row, only when its size is measured to strain Postgres; none
does today.

**7. The admin's picture of the system is derived, not drawn.** One module
inspects the pipeline, roles, contracts, tools, skills, queues and the
resolver and produces a graph. Every view (admin pages, `mix axonn.atlas`,
and a dev MCP when one is built) renders that graph.

**8. Every operator capability is also a command.** What the admin shows
about a run, a prompt or a resolution is available as a `mix axonn.*` task
with text and JSON output, so a Claude Code agent can inspect, replay and
explain without a browser.

**9. Stages are specialists around shared artifacts.** Each role does one
job, with its own tools, model profile and measures, and starts from a fresh
context: the artifacts it is given plus its own inputs. Nothing another role
said or read is passed on. Each artifact has one author role, and other
stages only propose changes to it, which the engine applies by rule:

- the briefer authors the product plan (what the person gets);
- the planner, or the coder when the planner is off, authors the build steps
  (how to change the code);
- the design lanes author designs, not plans.

A role's own earlier session may be resumed within its job. Another role's
session never is.

## Alternatives considered

- **A graph editor or YAML topology in the database.** Rejected: with one
  optional stage there is nothing to edit that a declared `optional:` flag
  does not cover, and a data-driven graph loses the compile-time check.
- **A lead model that spawns designer subagents in one CLI session.**
  Rejected: one crash loses every lane, per-lane stop, edit and metering
  disappear, and progress becomes whatever the model reports.
- **One planner role for product and build planning.** Rejected. The two
  jobs share an artifact, not a context. Product planning reads the person's
  words while they wait. Build planning reads the code made from the chosen
  design, which does not exist at briefing time. One role would blend two
  prompt families, tool sets and cost profiles under one name, so its numbers
  and experiments would say nothing about either job. The merge the evidence
  can justify is build planning into the coder, which reads the same files
  (the planner replay in `route-and-experiment`).
- **An external prompt and trace platform (Langfuse).** Its data model is
  adopted in part (immutable versions, configuration bundled with the
  prompt), with selection through the profile resolver in place of movable
  labels; the service is not, because tenant transcripts would leave
  Postgres and Garage.
- **Reactor or Temporal as the run engine.** Rejected: Reactor keeps state
  only in memory; runs here are long and wait on people, and Oban, gates and
  state machines already make them durable. Temporal is new infrastructure
  with no problem to solve.
- **A hosted flag or experiment service.** Rejected at this volume; a
  Postgres assignment table and replay evaluation cover it.
- **LaunchDarkly AI Configs.** The closest analogue: a versioned prompt with
  model and parameters per variation, targeted by context, with metrics per
  variation. The shape is adopted as profile layers and the manifest; the
  service is rejected, because it is hosted outside our audit log and
  tenancy.
- **Non-Claude models behind a gateway under the CLI.** Deferred: effort is
  rejected on non-Anthropic routes and OAuth bypasses the gateway URL
  (LiteLLM issues 22963, 39528).

## Consequences

- Each change in the list above cites this record instead of re-arguing it.
- A registry outage degrades to shipped defaults rather than failing a run.
- The designer role stage, whose `surfaces` output no consumer reads, is
  removed (`plan-the-project-in-the-brief`). The briefer's `settle` pass
  takes its place and its gate, guard and salvage, so a run has as many
  stages as before. Every product-plan revision a model writes comes from
  the briefer, including the one after the person's answers. A person
  never starts from a template: the platform picks one per lane, and only an
  operator's template edit opens one as it is.
- `ModelAccess.Credential`'s tenant-held keys are outside the resolver; their
  removal is a separate cleanup.
- Spark DSL for the pipeline is deferred until a second pipeline (the
  capture roles) moves onto the same engine.
