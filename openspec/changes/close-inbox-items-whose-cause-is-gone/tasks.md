# Tasks

- [x] 1.1 The failed login scopes of one scope are one alert (`coding-loop/FR-12431`; `Lagrange.Loop.HealthPass.Units`). Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/inbox_class_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- a session scope is its own family
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "an alert on a gone scope and an ask of a gone checkout close"
- [x] 1.2 A `failed`, `harness:delivery:` or `harness:finish:` item closes once its change moved on (`coding-loop/FR-12431`; `Lagrange.Loop.Inbox.clear/2`). Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/an_open_item_ends_with_its_reason_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- a `failed` item is left out; a `harness:delivery:` item is left out
  Caught-by: packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs -- "a failure and a harness alert end once their change moved on"
- [x] 1.3 An `oom_killed` item expires after 48 hours (`coding-loop/FR-10303`; `Lagrange.Loop.Inbox.expire/1`). Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `oom_killed` does not expire
  Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs -- "wait, notice, run_ended and oom_killed items older than 48 h close as expired"
