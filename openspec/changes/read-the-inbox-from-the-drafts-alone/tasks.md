## 1. Behaviour

- [ ] 1.1 (built on 2026-12-29 by lane lginbox-1229; tick it once the change is approved) `coding-loop/FR-12418/S1`, `S2` and `S3` in `packages/lagrange_loop/test/read_the_inbox_from_the_drafts_alone_test.exs`, then the drafts read alone, one query for the addressees and no withdrawal in `inbox` and `status`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/read_the_inbox_from_the_drafts_alone_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex, decide.ex and packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the drafts taken from the whole tree; the withdraw put back into `inbox`; one query per ask; the holds' addressee ignored
  Caught-by: packages/lagrange_loop/test/read_the_inbox_from_the_drafts_alone_test.exs -- "the planned drafts are those of the whole reading, and only the open changes are read", "the command moves no checkout and leaves a stale ask to the watch" and "the addressees of many asks come from one query" (the last two faults)
- [ ] 1.2 (built on 2026-12-29 by lane lginbox-1229; tick it once the change is approved) `coding-loop/FR-12418/S4` in `packages/gatehouse_openspec/test/gatehouse/open_spec/definitions_by_content_test.exs`, then the scan kept by content. {tokens: 10000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/definitions_by_content_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- `portable: true` dropped from the scan
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/definitions_by_content_test.exs -- "a second checkout of the same content reads no source file"

## 2. Host

- [ ] 2.1 {no-behavior: a measurement} On the loop host, time `mix lagrange.loop inbox` three times and read the Metric. {tokens: 3000} {tier: standard}
