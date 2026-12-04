## 1. Topics

- [x] 1.1 Name the tenant in the run topic, and replace `Events.join/1` with `join/2` that refuses a topic without the tenant; `RunFeed.follow_topic/3` passes the scope's tenant, and the admin experiments page uses `Experiments.subscribe/0`. Verify: `mix test test/lagrange/engine/events_tenant_topic_test.exs` in `packages/lagrange_engine` grades engine/FR-618/S1, S2 and S3, and the tests that subscribe to a run pass. {tokens: 60000}
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/events.ex -- the tenant test in `join/2` became `if true do`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/events_tenant_topic_test.exs -- "a topic that does not name the tenant is refused and subscribes to nothing"
  Result: events_tenant_topic_test, slot_nodes_test and platform_entry_test 8 passed on the merge with main; with the fault 2/3. No caller of `Events.join/1` or a bare `run:<id>` topic is left on main.
- [x] 1.2 Name the tenant in the image batch and host request topics, with `Hosting.host_requests_topic/2`. Verify: `mix test test/lagrange/model_access/images/batch_topic_test.exs` in `packages/lagrange_model_access` and `test/lagrange/hosting/host_request_broadcast_test.exs` in `packages/lagrange_hosting` grade engine/FR-618/S4. {tokens: 30000}
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/images/batch.ex -- `topic/2` dropped the tenant, `"images:#{project_id}"`
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/images/batch_topic_test.exs -- "a batch's slots reach its tenant's subscriber and not another tenant's on the project"
  Result: batch_topic_test passed with the model_access boot tests (27 passed); host_request_broadcast_test passed with extension_test (13 passed); with the fault 0/1.
- [x] 1.3 Report an unscoped topic in `Lagrange.Resource.PubSub.Check` and `mix pubsub.check`, with `ops/baselines/pubsub_topics.tsv`. Verify: `mix test test/lagrange/resource/pubsub_topics_test.exs` in `packages/lagrange_resource` grades platform/FR-340/S1, S2 and S3. Oracle: without the check a publication with no tenant passes. {tokens: 50000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/pubsub/check.ex -- `scan_topics/1` took no finding, `Enum.take(topic_findings(body), 0)`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/pubsub_topics_test.exs -- "a publication with no tenant is reported"
  Result: 4 passed after the test's fixture line was corrected to 7, where its `publish` call is; with the fault 1/4.
- [x] 1.4 Name the changed topics in the CHANGELOGs of engine, web_kit, model_access and hosting. Verify: each entry names engine/FR-618. {no-behavior: docs}

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
  Result: `MIX_ENV=test mix openspec.check` exit 0 on the lane at 2026-11-26; none of its warnings names this change, and `mix gatehouse.openspec.ids` reports 0 collisions.
