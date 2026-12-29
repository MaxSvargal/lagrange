## 1. The alert (`coding-loop/FR-12242`)

- [x] 1.1 Write S1 to S3 first in `packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs` over the two fixture logs, then match both spellings in `Lagrange.Loop.Verdict` and record `first_error`, `signature` and `outside` in `Lagrange.Loop.Runner.trace/5`. {tokens: 30000} {tier: deep}
  Verify: `gate_class_test.exs` and `verdict_corpus_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- match only the lower-case `could not compile dependency`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs -- a build that broke before any step is a harness red with a named cause
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex -- sign the first error line instead of the broken dependency
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs -- one broken dependency has one signature whatever file the compiler names first
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex -- call every red outside its change
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs -- a lint red lies outside only when it names no file the change touched
- [x] 1.2 Write S4 to S7 first in `packages/lagrange_loop/test/lagrange/loop/health_pass/repeated_red_test.exs`, then add `Lagrange.Loop.HealthPass.RepeatedRed` and the limit `same_reds`. {after: 1.1} {tokens: 40000} {tier: deep}
  Verify: `repeated_red_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/repeated_red.ex -- drop the rule of two changes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/repeated_red_test.exs -- two alike, a green between, one change alone and a capped run are none
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/repeated_red.ex -- ignore green runs
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/repeated_red_test.exs -- three alike of two changes are one alert that the next green closes
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/repeated_red.ex -- ignore `outside`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/repeated_red_test.exs -- a lint red counts only when its error is in no file of its change
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- match only the lower-case `could not compile dependency`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/repeated_red_test.exs -- a broken dependency goes from the gate log to the alert and reaches no coder
