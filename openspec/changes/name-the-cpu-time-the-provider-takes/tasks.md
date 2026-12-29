## 1. The figure (`testing/FR-12272`)

- [ ] 1.1 Keep readings of the steal and give the last ten minutes (`testing/FR-12272/S2`, `S3`). {tokens: 10000} {tier: standard}
  Verify: `packages/gatehouse/test/gatehouse/steal_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/steal.ex -- a reading of any age counts
  Caught-by: packages/gatehouse/test/gatehouse/steal_test.exs -- "no reading of the last twenty minutes or no steal column leaves it out"
- [ ] 1.2 Put it in the verdict rows and take a reading as a gate starts (`testing/FR-12272/S1`). {tokens: 8000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- a gate run takes no reading
  Caught-by: packages/gatehouse/test/gatehouse/steal_test.exs -- "a gate run takes a reading as it starts"

## 2. The alert (`coding-loop/FR-12422`)

- [ ] 2.1 Alert once over the bound for an hour, naming the hours (`coding-loop/FR-12422/S1`, `S2`). {tokens: 10000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/health_pass/steal_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/steal.ex -- every hour is named, over the bound or not
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/steal_test.exs -- "an hour over the bound is one alert that names the provider and the hours"

## 3. The bound (`coding-loop/FR-523`, `coding-loop/FR-673`)

- [ ] 3.1 Hold the load against the cores that are left (`coding-loop/FR-523/S3`). {tokens: 8000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs` and `gate_route_compile_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/load_admission.ex -- the bound counts every core
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs -- "coding-loop/FR-523/S3 a stolen core is no free one"
