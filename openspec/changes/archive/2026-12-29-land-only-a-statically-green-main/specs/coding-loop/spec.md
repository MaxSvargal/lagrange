## ADDED Requirements

### Requirement: `coding-loop/FR-10187` - a red outside the task's diff is main's

A gate red whose findings all name files outside the task's diff against its
base SHALL be `outcome: red_main`, never `red_agent`. It SHALL spend none of the
run's retries or resumes and SHALL park as main's, of kind `red_main`; the loop
SHALL open one main repair and resume the run once main's static steps are
green again. `mix lagrange.upgrade` and the pin raise SHALL treat a precommit
red only in files the run did not touch as `red_main` and keep the raised pin.
A red with any finding that names no file stays `red_agent`.

#### Scenario: findings outside the diff {#coding-loop/FR-10187/S1}
- **GIVEN** a task whose diff is `mine.ex` and `new.ex`
- **WHEN** its precommit is red on `.gatehouse.exs` and `a.ex` alone
- **THEN** the outcome is `red_main`; a red that also names `mine.ex`, or a finding with no file, is `red_agent`

#### Scenario: the upgrade keeps the raised pin {#coding-loop/FR-10187/S2}
- **GIVEN** a pin upgrade whose precommit is red only on `lib/product.ex`, which the upgrade did not touch
- **WHEN** `mix lagrange.upgrade` runs
- **THEN** the upgrade's rewrites stay and nothing is restored

### Requirement: `coding-loop/FR-10188` - the watch judges each main tip with the static steps

After each landing on a product's main the watch SHALL run the static steps of
`gates/FR-1992` on the new tip, once per tip. A red tip SHALL open the main
repair at once, one per tip.

#### Scenario: one judgement per tip {#coding-loop/FR-10188/S1}
- **GIVEN** a main tip the static steps find red
- **WHEN** the watch ticks twice
- **THEN** the tip is judged once and the main repair holds its proof
