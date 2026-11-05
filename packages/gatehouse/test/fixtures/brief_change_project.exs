%{
  ".gatehouse.exs" => """
  [
    gates: Gatehouse.BriefChangeTest.Gate,
    graph: [namespace: Lagrange, contexts: "contexts.exs"],
    brief: [
      trees: [{"packages/lagrange_kernel", "packages/lagrange_kernel/lib/lagrange"}],
      tests: "test/lagrange"
    ],
    docs: [paths: ["docs/agents/*.md"]]
  ]
  """,
  "contexts.exs" => """
  %{
    "Lagrange" => [layer: :l3],
    "Outbox" => [layer: :l1, rank: 1, exports: [Lagrange.Outbox.BriefRelay]],
    "Jobs" => [layer: :l1, rank: 2, exports: [Lagrange.Jobs.BriefWorker]]
  }
  """,
  "packages/lagrange_kernel/lib/lagrange.ex" => "",
  "packages/lagrange_kernel/lib/lagrange/outbox.ex" => "",
  "packages/lagrange_kernel/lib/lagrange/outbox/brief_relay.ex" => "",
  "packages/lagrange_kernel/lib/lagrange/jobs.ex" => "",
  "packages/lagrange_kernel/lib/lagrange/jobs/brief_worker.ex" => "",
  "packages/lagrange_kernel/test/lagrange/outbox_test.exs" => "",
  "packages/lagrange_kernel/test/lagrange/jobs_test.exs" => "",
  "docs/agents/outbox.md" => """
  ---
  paths:
    - "packages/lagrange_kernel/lib/lagrange/outbox/**"
  ---
  # Outbox

  A relay never sends a row its transaction has not committed. (unenforced)

  Background prose that states no rule.
  """,
  "docs/agents/workers.md" => """
  ---
  paths: ["packages/lagrange_kernel/lib/lagrange/jobs/**"]
  ---
  # Workers

  A worker must be idempotent. (unenforced)
  """,
  "docs/agents/general.md" => """
  # General

  Always run the gate. (unenforced)
  """,
  "openspec/specs/fixture-kernel/spec.md" => """
  ### Requirement: `fixture-kernel/FR-001` - a relay drains the outbox

  `Lagrange.Outbox.BriefRelay` drains it.

  ### Requirement: `fixture-kernel/FR-002` - a worker runs a job

  `Lagrange.Jobs.BriefWorker` runs it.
  """,
  "openspec/changes/fixture/proposal.md" => """
  ## Why

  The worker in `packages/lagrange_kernel/lib/lagrange/jobs.ex` is not this change's.

  ## Impact

  - `packages/lagrange_kernel/lib/lagrange/outbox.ex`
  """,
  "openspec/changes/fixture/tasks.md" => """
  ## 1. Relay

  - [ ] 1.1 Drain `packages/lagrange_kernel/lib/lagrange/outbox.ex` in batches.
  """
}
