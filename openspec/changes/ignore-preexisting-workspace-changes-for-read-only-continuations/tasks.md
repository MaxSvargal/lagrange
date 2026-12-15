## 1. Engine

- [x] 1.1 Reproduce the problem in the existing engine continuation suite using a non-writing role, an already dirty workspace and an unreadable result with successful harness status. Prove it settles after one invocation. Preserve writer behavior and explicit turn limits. Add the minimum capability guard using existing pipeline role capabilities. Record fault injection and run focused engine gates. Return an isolated verified revision from the supplied pin. No shared-main merge, deployment, published pin or real customer action. {tokens: 55000}
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:158 -- drop writes?(context) from out_of_room?
  Caught-by: packages/lagrange_engine/test/lagrange/engine/stage_continuation_count_test.exs:171 -- "agents/FR-1951/S1 a read-only role sees pre-existing changes" gets :continue instead of :settle
