## ADDED Requirements

### Requirement: `coding-loop/FR-497` - the steward runs one pass in shadow

`mix lagrange.loop steward --dry-run` SHALL decide each policy entry and
trigger an act pass would consider by the same reads and checks, the
model's pick of a listed option and a converge's read-only check included.
It SHALL record each decision on standard output and as a decision-log row
marked shadow, naming the policy entry, the trigger row, the outcome (the
action and the option picked, an escalation and its kind, or a skip), the
command it would run, and why. It SHALL run no verb that changes the
repository, the host or the loop: no land, rerun, deploy, approve, answer
or converge, no write of the steward's state, no verdict-stream row, no
digest entry and no alert. A held steward's shadow pass SHALL name the hold
and still record each decision. An act pass after a shadow pass SHALL take
the same triggers it would have taken had the shadow pass not run.

#### Scenario: a shadow pass decides as an act pass {#coding-loop/FR-497/S1}
- **GIVEN** a policy that allows landing the batches of `product` and converging only its `loop_host` role, a green prepush row of a batch naming `lane/a`, and a converge row whose `--check` also changes the `firewall` role
- **WHEN** `mix lagrange.loop steward --dry-run` runs
- **THEN** its output and the decision log each hold one shadow record that would land the batch with the land command, and one that would escalate the converge as outside the policy naming `firewall`, and no land or converge ran

#### Scenario: a shadow pass leaves nothing behind {#coding-loop/FR-497/S2}
- **GIVEN** the policy and rows of S1
- **WHEN** a shadow pass runs and then a pass without `--dry-run`
- **THEN** the state file, the verdict stream and the inbox are byte for byte what they were before the shadow pass, and the act pass lands the batch once and escalates the converge once

#### Scenario: the model pick in shadow {#coding-loop/FR-497/S3}
- **GIVEN** a policy entry that answers an overflow ask with one of `continue`, `split` or `rewrite`, an ask row of a run, and a model that picks `split`
- **WHEN** a shadow pass runs
- **THEN** the model is asked once, the record names `split` and the answer command it would run, and the run's ask is not answered

#### Scenario: a held steward in shadow {#coding-loop/FR-497/S4}
- **GIVEN** a steward held by `mix lagrange.loop pause --steward --by orchestrator`, and the policy and rows of S1
- **WHEN** a shadow pass runs
- **THEN** its first record names the hold and the orchestrator who placed it, the land and converge records follow, and the hold is still in place
