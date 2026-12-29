## 1. Proof steps the platform fails

- [x] 1.1 Write `agents/FR-548/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/mix_command_test.exs`, with the fake launcher printing a race signature from its skipped form; red while the skipped form answers its own failure. Then add the rerun of design D1 to `Lagrange.Hosting.MixCommand.command/2`. Verify S1 to S3 and `agents/FR-354/S1` to `S4`. Fault-injection plan: rerun on any failure; S3 fails. Second: keep the marker on rerun; S2's next step skips. Oracle: a command that always runs the checked form passes S1 and fails `agents/FR-354/S1`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mix_command.ex -- the skipped form reruns on any failure
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mix_command_test.exs -- "a skipped step that failed on its own is not run again"
- [x] 1.2 Write `sandbox/FR-319/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/completion_redirect_test.exs` and `probe_links_served_test.exs`; red while the path goes out raw. Then build every probe URL through `url/2` by design D2. Verify S1, S2 and the existing redirect and links cases. Fault-injection plan: encode `%` too; the already-encoded route of S1 answers 404. Oracle: a probe that encodes the failure text fails S2.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/probe.ex -- the probe URL encodes `%` too
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/completion_redirect_test.exs -- "a route with letters outside ASCII is asked percent-encoded"
- [x] 1.3 Write `sandbox/FR-312/S3` first in `packages/lagrange_hosting/test/lagrange/hosting/script_queue_test.exs`, a `MIX_ENV=test` mix command holding its turn while a dev mix command for the same sandbox runs; red while the turn is keyed on the sandbox alone. Then key `Lagrange.Hosting.Script.in_turn/3` on the sandbox and the command's build directory by design D7. Verify S1 to S3. Fault-injection plan: key on the whole command; S1's two dev commands overlap. Oracle: a key without the env fails S3.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/script.ex -- the turn is keyed on the whole command
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/script_queue_test.exs -- "sandbox/FR-312/S1: two mix commands for one sandbox run one at a time"

## 2. Model choices for the coder

- [x] 2.1 Write `model-access/FR-077/S1` to `S3` first in `packages/lagrange_model_access/test/lagrange/model_access/fast_output_test.exs` and `S4` in `packages/lagrange_engine/test/lagrange/engine/profiles/fast_output_test.exs`; red while no cap grants fast output. Then add `PlanCap.fast_output` (one migration), seed it for `enterprise`, carry it through `Profiles` to the launch's `fast:` and wire the CLI, API and price by design D3. Verify S1 to S4 and the catalog and prompt-cache cases. Fault-injection plan: send fast to every model; S2's Sonnet launch sets fast mode. Oracle: a launch that ignores the cap fails S4.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/cli/args.ex -- every launch is taken as fast-capable
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/fast_output_test.exs -- "a granted CLI launch of Opus 5.5 sets fast mode, any other launch does not"
- [x] 2.2 Write `agents/FR-549/S1` to `S3` first in `packages/lagrange_engine/test/lagrange/engine/profiles/rung_model_test.exs`; red while a rung names only a tier. Then cast and resolve a rung's `model` by design D4. Verify S1 to S3. Fault-injection plan: skip the cap check; S2's attempt runs above the cap. Oracle: a rung model the catalog does not hold casts, and S3 fails.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/profiles.ex -- a rung's model is run without the cap check
  Caught-by: packages/lagrange_engine/test/lagrange/engine/profiles/rung_model_test.exs -- "a rung model only a tier above the cap binds is not run"

- [x] 2.3 Write `engine/FR-545/S3` first in `packages/lagrange_model_access/test/lagrange/engine/roles/model/tool_calls_test.exs`; red while `Cli.Events.tool_events/1` drops the envelope's `parent_tool_use_id`. Then carry it on every fact and write it as `"parent_tool_use_id"` in `ToolCalls.payload/2` by design D8. Verify S3 and the tool-call, harness-wire and delegated-protocol cases. Fault-injection plan: write the key as `nil` when absent; S3's top-level row has the key. Oracle: a parser that reads the parent only on `assistant` fails S3 on the `user` row.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/roles/model/tool_calls.ex -- `parent_tool_use_id` written as `nil` when absent
  Caught-by: packages/lagrange_model_access/test/lagrange/engine/roles/model/tool_calls_test.exs -- "a sub-agent's call names the call that spawned it, in its facts and rows; a top-level call does not"
- [x] 2.4 Write `agents/FR-550/S1` first in `packages/lagrange_engine/test/lagrange/engine/profiles/build_tools_test.exs`, over a pipeline whose coder works in the workspace, and `S2` in `packages/lagrange_model_access/test/lagrange/model_access/build_tools_test.exs`; red while the build tools and the catalog lack `Agent`. Then add `Agent` to `@build_tools` and to the catalog's built-in tools by design D9. Verify S1, S2, the catalog and profile-resolve cases. Fault-injection plan: add `Agent` to the defaults only; S2 finds it uncatalogued. Oracle: a default naming `Task` passes the catalog check and fails S1.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex -- `Agent` left out of the built-in tools
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/build_tools_test.exs -- "the catalog holds Agent beside Task, and a launch naming it passes it in --tools"

## 3. The owner page

- [x] 3.1 Write `platform/FR-273/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/owner_list_test.exs`; red while no generator exists. Then add `mix lagrange_gen.gen.owner_list` by design D5, with its seam entry and usage rule. Verify S1 and S2. Fault-injection plan: drop the insertion guard; S1's second run lists Orders twice. Oracle: a generator without `@shortdoc` fails S2.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.owner_list.ex -- the insertion guard never matches
  Caught-by: packages/lagrange_gen/test/lagrange_gen/owner_list_test.exs -- "the owner page lists the resource's rows newest first, with its test, once"

## 4. Warm mix node

- [ ] 4.1 Build the warm mix node of design D6. Not built in this change: D6 records why (no long-lived sandbox process, no test kit for one) and the product-side batching to take first.

## 5. The web kit

- [x] 5.1 Remove `LagrangeWeb.Shell.Canvas.AgentCursors` and `LagrangeWeb.Shell.Canvas.AgentPresence` from `packages/lagrange_web_kit`; Axonn holds them as `AxonnWeb.Studio.AgentCursors` and `AxonnWeb.Studio.AgentPresence`. Give `Shell.Transcript` a private tone helper with the same six tones, paired with `lanes` in order, nil for an unknown name. Verify the transcript-pane, feed, activity and lane-words cases. {no-behavior: its module was removed by c0a75341aa}
