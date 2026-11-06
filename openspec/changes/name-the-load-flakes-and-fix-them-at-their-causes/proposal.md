## Why

Lanes running beside each other on one machine kept hitting tests that
fail only under load (debt register items 79, 84, 92 and 102), and each
lane worked around them instead of fixing them. `keep-the-package-suites-honest`
fixed some at their causes (merged in e398b71b): `HttpTest`
(`testing/FR-318`), `SourceRulesTest`'s wall-clock walk, `ReportTest`'s
history build, `compaction_pass_log_test.exs` (now `async: false` for the
idle runs it counts), and the `gatehouse_openspec` archive property's
timeout (its design D13). Eight remain, unnamed by any change:

| Test | Package | Cause hypothesis |
|---|---|---|
| `Lagrange.Outbox.DurableSignalTest` | kernel | H1: `assert_received` and `refute_received` check the mailbox with no wait, after a commit whose signal another process delivers |
| `HeavyRunTest` `testing/FR-935/S5` | gatehouse | H2: child `elixir` VMs must print their first line within 30 s; VM boot under load takes longer |
| `transition_signals_test.exs:73` (`engine/FR-559/S2`) | engine | H3: the refusal flag lives in the test process's dictionary and the check has no wait, so it holds only while the trigger's job runs inline in that process |
| `directive_exactly_once_test.exs` | engine | H4: the concurrent cases check out unsandboxed connections that outlive a case under load, so the next case meets their rows or an exhausted pool |
| `Mix.Tasks.Gatehouse.RunTest` | gatehouse | H5: a whole in-process gate run over a fixture repository against ExUnit's 60 s timeout |
| `ReportedOverflowTest` | gatehouse | H6: as H5, inside `File.cd!/2` |
| `GraphSeedRanksTest` | gatehouse | H7: each test builds a git repository, a remote and a Mix project; the subprocesses pass the 60 s timeout under load |
| `MaintainTest` `--json` case | gatehouse | H8: the case decodes standard output that an async neighbour can write to, so one stray line breaks the decode |

There is no shared way to reproduce a failure under load: each lane
loaded the machine by hand, and a fix proven by running the test alone
proves nothing (15 of 15 alone on `main`, MEASURED 2026-11-05 in
`keep-the-package-suites-honest` task 1.1).

A second gate defect came out of the same lanes (item 100):
`Gatehouse.SourceRules.Telemetry` calls each declared module's
`events/0`, and `Lagrange.Observability.Catalog.events/0` reads
`config :lagrange_kernel, :product`, which only the test config sets. A
`mix gatehouse.run precommit` typed in `:dev` crashes with an
`ArgumentError` instead of reporting. The rule also cites
`testing/FR-026`, which is the "a test does not scan source" rule, not
the telemetry one.

## What Changes

- **A load harness.** `mix gatehouse.flake <path>[:line]` runs a test
  file a set number of times, each with a fresh seed, beside a set
  number of busy OS processes, and prints each failure with its seed.
- **Each of the eight flakes is reproduced under the harness, its
  hypothesis confirmed or refuted by a fault injection, and fixed at its
  cause**, or, when no cause is found in one session, quarantined with
  an owner and a date through the existing `gatehouse.quarantine` tags,
  with the evidence written under its task.
- **The telemetry rule gives a verdict in every env** and cites a
  requirement of its own.
- The residual risks of the fixed flakes (`compaction_pass_log_test.exs`
  and the `gatehouse_openspec` properties) are re-run under the harness
  once, with the result recorded.

## Non-Goals

- Widening timeouts or adding retries or sleeps (`openspec/config.yaml`'s
  flake rule refuses them).
- Moving tests to another tier to hide them.
- `engine/FR-562`'s prose being wider than its code (debt item 102, first
  half): that is an `engine` requirement, handed to its owner.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1047` and `testing/FR-1048`.

## Impact

- `packages/gatehouse`: a `mix gatehouse.flake` task, `Gatehouse.SourceRules.Telemetry`.
- `packages/lagrange_kernel`: `Lagrange.Observability.Catalog` (no
  runtime read in `events/0`), `DurableSignalTest`.
- `packages/lagrange_engine`: two tests named above.
- `packages/gatehouse`: five tests named above.
- `docs/agents/measurements.md`: one MEASURED row per repeat run.

## Consumers

- Axonn, Reelsberry, RESHER: can run `mix gatehouse.flake` on their own
  suites. Cost: none. A product whose telemetry module read config in
  `events/0` now gets a finding in `:dev` instead of a crash.
