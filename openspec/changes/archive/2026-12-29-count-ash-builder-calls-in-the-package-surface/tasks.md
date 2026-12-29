## 1. Builder calls and tuples

- [x] 1.1 Write `testing/FR-1256/S1` to `S3` first in `packages/gatehouse/test/gatehouse/package_surface_callers_test.exs` over fixture modules compiled in the test; red while `Callers.read/1` has no `actions:` or `ambiguous:`. Then add the builder and tuple clauses to `callers.ex` by design D2 and D3. Verify S1 to S3 and `package_surface_test.exs`. Fault-injection plan: count a variable action as a call to the first resource with that name; S1's `ambiguous:` assertion fails. Oracle: entering `Ash.can?` passes S1 and fails S2; letting `{:ok, :done, []}` reach any `done` fails S3. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/callers.ex:224 -- a variable action counts as a call to the resource
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_callers_test.exs:31 -- "a literal builder action counts for its resource and a variable one is ambiguous"
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/callers.ex:133 -- a tuple reaches every arity
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_callers_test.exs:88 -- "a tuple of a scanned module reaches its arities from the argument count"

## 2. Graph

- [x] 2.1 Write `testing/FR-1257/S1` and `S2` first in the same file; red while `read/1` returns no `graph`. Then build `graph` and derive `calls` from it by design D1. Verify S1, S2, `package_surface_test.exs`, `package_surface_cache_test.exs` and the surface step on this repository with an unchanged baseline. Fault-injection plan: key an edge by the module instead of the function node; S1 fails on the calling node. Oracle: dropping the line passes the edge assertion and fails S1's line assertion. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/callers.ex:119 -- an edge is keyed by the module, not by the calling function
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_callers_test.exs:122 -- "an edge runs from the calling function to the callee with its line"

## 3. Facade rule

- [x] 3.1 Write `testing/FR-1258/S1` to `S3` first in `packages/gatehouse/test/gatehouse/package_surface_facades_test.exs`; red with no `facades:` key. Then read `facades:`, `from:`, `exempt:`, `routes:` and `default_route:` in the `package_surface:` settings and fail the step by design D4. Verify S1 to S3, and that this repository's `.gatehouse.exs` without the keys behaves as before. Fault-injection plan: match a route by plain string prefix; `Lagrange.ResourceX` takes `Lagrange.Resource`'s facade and S1's route assertion fails. Oracle: reading test modules passes S1 and fails S2. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface.ex:1066 -- a route matches by a plain string prefix
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_facades_test.exs:44 -- "a lib module outside the facades fails naming its file, line, call and facade"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate count-ash-builder-calls-in-the-package-surface --strict`. {tokens: 15000} {no-behavior: runs the gates; changes no code}
