## ADDED Requirements

### Requirement: `coding-loop/FR-811` - a suite red names its failing tests to the coder

When a gate exits non-zero, ends no step `environment`, and neither its JSON lines nor a summary line name a failing step, the check SHALL take its findings from the test suite's own red before it reads a compile failure, a seat output (`coding-loop/FR-796`) or a harness fault (`coding-loop/FR-525`). Each `FILE:LINE` entry of the last `fails alone:` line SHALL be one agent-owned finding of step `test` with that file and line, whose message holds the failure block the output printed for that file and line, or `fails alone` when it printed none. With no `fails alone:` line, each numbered ExUnit failure block (`N) test NAME (MODULE)` followed by a `FILE:LINE` line) SHALL be one such finding. A check with such findings SHALL end `environment: nil`, and the runner SHALL send it to the coder as a red it owns, with no park and no local rerun.

#### Scenario: the fails alone line names two tests {#coding-loop/FR-811/S1}
- **GIVEN** seat output with no JSON line and no summary line that ends `** (Mix) the suite failed in: test-r0+12`, then `fails alone: test/support/fixtures/registry_test.exs:86 (test-r0+12, rank 3), test/suite/serial_reasons_test.exs:20 (test-r0+12, rank 5)`, with the block `1) test the registry of company resources has one row ... (ResherTest.Fixtures.RegistryTest)` over `test/support/fixtures/registry_test.exs:86` printed above, and exit 1
- **WHEN** the loop parses it
- **THEN** the check holds two agent-owned findings of step `test`, one with file `test/support/fixtures/registry_test.exs` and line 86 whose message holds `Assertion with == failed`, one with file `test/suite/serial_reasons_test.exs` and line 20, and its environment is nil

#### Scenario: ExUnit failure blocks without a fails alone line {#coding-loop/FR-811/S2}
- **GIVEN** output with no JSON line, no summary line and no `fails alone:` line, holding the blocks `1) test a (A)` over `test/a_test.exs:12` and `2) test b (B)` over `test/b_test.exs:7`, then `Failed: 2 tests`, and exit 1
- **WHEN** the loop parses it
- **THEN** the check holds two agent-owned findings of step `test`, for `test/a_test.exs` line 12 and `test/b_test.exs` line 7, and its environment is nil

#### Scenario: the runner sends a named suite red to the coder {#coding-loop/FR-811/S3}
- **GIVEN** a run whose seat check returns the output of S1, and a stub coder
- **WHEN** the runner judges the turn
- **THEN** the run records a `repair` with the two findings, no `harness_fault` event and no ask is recorded, and the gate is not run again on the local host before the repair

### Requirement: `coding-loop/FR-812` - a test that leaves the checkout unclean is a finding

When gate output holds the line `the lanes left the machine or checkout unclean:`, each indented line under it that reads `PATH: a test wrote it into the checkout; ...` or `PATH: links back into the checkout` SHALL be one agent-owned finding of step `test` with file `PATH` and the line as its message, in addition to any finding of `coding-loop/FR-811`. A red whose only finding is such a line SHALL end `environment: nil`, not `harness`.

#### Scenario: a suite red with an asset build in the checkout {#coding-loop/FR-812/S1}
- **GIVEN** the output of `coding-loop/FR-811/S1` followed by `the lanes left the machine or checkout unclean:` and `  priv/static/assets/: a test wrote it into the checkout; build under System.tmp_dir!/0`
- **WHEN** the loop parses it
- **THEN** the check holds the two findings of `coding-loop/FR-811/S1` and a third of step `test` with file `priv/static/assets/` whose message holds `build under System.tmp_dir!/0`

#### Scenario: an unclean checkout alone {#coding-loop/FR-812/S2}
- **GIVEN** output whose tests all passed, ending `** (Mix) the lanes left the machine or checkout unclean:` and `  priv/static/assets/: a test wrote it into the checkout; build under System.tmp_dir!/0`, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one agent-owned finding of step `test` with file `priv/static/assets/`, and its environment is nil
