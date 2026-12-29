## 1. The record

- [x] 1.1 Write `testing/FR-12202/S1` to `S4` first in `packages/gatehouse/test/gatehouse/code_links/record_test.exs`, then add `Gatehouse.CodeLinks.Tracer` and `Gatehouse.CodeLinks.Record` (design D1). Start from the walk of `PackageSurface.Callers`. Rung: `case`, over small projects compiled in a scratch directory. Oracle: the links of each fixture, written by hand. Fault-injection plan: drop the compile-time dependencies from the key, and S4 fails; keep strings from the configuration, and S2 fails; ignore macro events, and S1 fails. Verify S1 to S4. {tier: deep}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/code_links/record_test.exs` passes, 6 tests; all 6 failed before the modules existed.
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:89 -- `write/3` keeps no path of `deps`, so the key holds the source file alone
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:198 -- "testing/FR-12202/S4 a changed macro writes the record of its user again"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:105 -- `configuration/4` keeps the values of the environment, strings included
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:149 -- "testing/FR-12202/S2 a configuration gives its module names and no other value"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/definitions.ex:112 -- `run/2` ignores the macro events
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:56 -- "testing/FR-12202/S1 a call through a macro and one through an import both link"
  Verify: after the fixes to the same-second edit, the checkout's path and the tree outside git, `cd packages/gatehouse && mix test test/gatehouse/code_links` passes, 12 tests; the four new ones failed before the fixes.
  MEASURED 2026-12-29: of the 3490 stored records, over 2425 source files of 27 packages, none holds the path of its checkout.
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:275 -- `late?/3` does not compare the size and digest Mix holds for a source
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:244 -- "a file edited in the second its compile started has no record, one Mix touched has one"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:182 -- `built/1` takes the tracer's start for Mix's, so a source Mix touched counts as edited
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:244 -- "a file edited in the second its compile started has no record, one Mix touched has one"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:258 -- `late/3` takes a script written in the second the run started
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:277 -- "a script written in the second its run started has no record"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/record.ex:132 -- `portable?/2` passes every record
  Caught-by: packages/gatehouse/test/gatehouse/code_links/record_test.exs:300 -- "a file whose record would hold the path of its checkout has none"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links.ex:40 -- `compile/2` asks for the store of a tree outside git
  Caught-by: packages/gatehouse/test/gatehouse/code_links/compile_test.exs:103 -- "a tree outside git compiles untraced and in silence"
- [x] 1.2 Load the tracer in the compile step and in `Gatehouse.Tests.Recorder.attach/0`, and store the records beside the passes. Record here, as `MEASURED <date>` with the host, the time of a full compile of `packages/gatehouse` with and without it, and of a compile after one changed file. Rung: `case`. Oracle: a file compiled once by the step and a test file loaded once by a run each have one record. Fault-injection plan: raise inside the tracer, and the compile still passes and names the file. Verify that the full compile grows by at most 40 %. {tier: standard} {after: 1.1}
  MEASURED 2026-12-29 on an Apple M3 Max with 14 cores, shared with other sessions, `mix compile` of `packages/gatehouse` in the test environment, writing the records included, runs with and without the tracer interleaved. The load average over a minute was 37 to 184, so wall time varies more between equal runs than between the two kinds; processor time is the steadier figure.
  - Full compile, 382 files, processor time, 5 runs each: median 24.03 s without, 25.19 s with, 5 % more. Wall time of the same runs: 11.72 s without, 13.81 s with, 18 % more.
  - Full compile, wall time, 7 runs each before that: median 17.31 s without (7.37 to 24.04), 13.51 s with (8.70 to 28.81).
  - After one changed file, which compiles 3, wall time, 7 runs each: median 2.60 s without (1.59 to 5.03), 2.23 s with (1.96 to 3.31).
  Verify: `cd packages/gatehouse && mix test test/gatehouse/code_links` passes, 8 tests; the full compile grows by less than 40 %.
  Fault-injection: packages/gatehouse/priv/code_links/tracer.ex:37 -- `trace/2` without its rescue, so what the tracer raises reaches the compiler
  Caught-by: packages/gatehouse/test/gatehouse/code_links/compile_test.exs:86 -- "a tracer that fails names the file and the compile passes"
  Fault-injection: packages/gatehouse/priv/code_links/tracer.ex:67 -- `count/4` raises on each remote call; the compile exits 0 and names the file, which gets no record
  Caught-by: packages/gatehouse/test/gatehouse/code_links/compile_test.exs:47 -- "a file the step compiles and a test file a run loads have one record each"

## 2. The graph

- [x] 2.1 Write `testing/FR-12203/S1` and `S2` and `testing/FR-12205/S1` and `S2` first in `packages/gatehouse/test/gatehouse/code_links/graph_test.exs`, then add `Gatehouse.CodeLinks.graph/2` with the rules of design D3 and the fallback of D5, `--unresolved`, and the sources in `--explain`. Rung: `table`, one row per kind of code. Oracle: the links of each row, by hand. Fault-injection plan: drop a file with no record in place of widening it, and FR-12205/S1 fails; widen a place that lists modules, and S2 fails. Verify the four scenarios. {tier: deep} {after: 1.1}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/code_links/graph_test.exs` passes, 6 tests; `testing/FR-1374/S4` in `affected_since_base_test.exs` pins the printed chain too.
  MEASURED 2026-12-29 on this repository, 6448 files: 95425 nodes and 329328 links in 3.5 to 4.3 s after the closure's 9.5 to 11.5 s; the chains of 200 tests in 0.7 to 1.0 s. 4157 files have no record, 3347 of them scripts, which get one only when a run loads them. `--unresolved` lists 57 places.
  MEASURED 2026-12-29 against the text rules, over the files with a record: of 39536 links from function to function, 5531 have no path of two links in the new graph. 5415 stay in one module; 40 of these were read, each a variable or key named like a function. 116 cross modules; those read were branches not compiled in the test environment, quoted code linked where it expands, or a variable's name.
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/graph.ex:53 -- a file with no record gets no links in place of the module links
  Caught-by: packages/gatehouse/test/gatehouse/code_links/graph_test.exs:131 -- "a file with no record is widened alone and named"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/graph.ex:54 -- a function that calls `:code.all_loaded/0` is linked to all of every module
  Caught-by: packages/gatehouse/test/gatehouse/code_links/graph_test.exs:197 -- "a place that lists modules or evaluates a text is listed and widens nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links/graph.ex:80 -- a second source replaces the first
  Caught-by: packages/gatehouse/test/gatehouse/code_links/graph_test.exs:115 -- "a link two sources give is one link with both"
- [ ] 2.2 Write `testing/FR-12204/S4` first in `packages/lagrange_resource/test/lagrange/discovery_test.exs` and `S1` to `S3` in `packages/gatehouse/test/gatehouse/code_links/declared_test.exs`, then add `Lagrange.Discovery.modules/1` and the rules for finders, tasks of a gate step, templates and names in test strings (design D4). Move `platform_application.ex` and the finders in `lagrange_test_kit` to it. Rung: `case`. Oracle: the modules each fixture holds, by hand. Fault-injection plan: link a finder to every module, and S1 fails; link a step table to all its tasks, and S2 fails. Verify S1 to S4 and the tests of both packages. {tier: deep} {after: 2.1}
- [ ] 2.3 Take the links between code of the node closure from `Gatehouse.CodeLinks` and delete the rules of `Gatehouse.Tests.Reach` it replaces in the same commit. Each test of `reach_test.exs` stays or is listed here with the requirement that replaces it. Record here the lines deleted, and the design's two tables again for gatehouse, `lagrange_admin_kit`, `lagrange_kernel` and `lagrange_engine` with every file that misses run alone. Rung: `escape: a comparison over real packages`. Oracle: the calls of the traced runs. Fault-injection plan: remove the finder rule, and engine's misses rise. Verify that no package misses more than the prototype did, that gatehouse and `lagrange_admin_kit` miss 0, and that no mean is above the module closure's. {tier: deep} {after: 2.2, 1.2}
- [ ] 2.4 Write `testing/FR-12207/S1` and `S2` first in `packages/gatehouse/test/gatehouse/code_links/rules_test.exs`, then keep the rules in one list with fixture and miss, and add `--stats --base`. Rung: `table`, with the numbers 100, 105 and 106. Oracle: the spec's numbers. Fault-injection plan: compare the sum over packages in place of each package, and S2 fails. Verify S1 and S2. {tier: standard} {after: 2.3}

## 3. The recorded runs

- [ ] 3.1 Write `testing/FR-12206/S1` to `S4` first in `packages/gatehouse/test/gatehouse/code_links/runs_test.exs`, with an injected runner, then add `--against-runs` and `--write` and the links of `recorded_links.tsv` (design D6). Rung: `case`. Oracle: the rows and selections of the four scenarios. Fault-injection plan: skip the run of the file alone, and S2 fails; drop links the runs did not execute, and S3 fails. Verify S1 to S4. {tier: deep} {after: 2.3, select-tests-by-what-they-cover#1.4}
- [ ] 3.2 Run it on the loop host against the first published coverage record. Record here the missing links per package, the time, and for each link the rule or declaration it needs or the reason it stays a row. {no-behavior: a measurement} {tier: standard} {after: 3.1}

## 4. The other readers, one commit each

- [ ] 4.1 Write `testing/FR-12208/S1` first in `packages/gatehouse/test/gatehouse/code_links/bytecode_test.exs`, then read `Gatehouse.PackageSurface.Callers` from the record and delete its walk. Compare both answers on this repository and on one product's build, and list each difference here with the code that decides it. Rung: `case`. Oracle: the present tests of `Callers`, unchanged. Fault-injection plan: drop captures from the walk. Verify S1 and those tests. {tier: standard} {after: 2.3}
- [ ] 4.2 The same for `Gatehouse.UiReachability.Calls`, with the stop at `Ash.can?` kept. Rung: `escape: the present tests grade it`. Oracle: the present tests, unchanged. Fault-injection plan: walk into `Ash.can?`, and they fail. {tier: standard} {after: 4.1}
- [ ] 4.3 The same for the calls of `Gatehouse.Doctests`, then write `testing/FR-12208/S2` in `bytecode_test.exs`. Rung: `case`. Oracle: the list of files that read `debug_info`, one long. Fault-injection plan: leave the walk of `Doctests` in place, and S2 fails. Verify S2. {tier: standard} {after: 4.2}
- [ ] 4.4 Compare the compile edges of the record with `mix xref` for every package. When they agree, `Gatehouse.CompileConnected` reads the record and its call of `mix xref` goes; when they do not, list the differences here and leave it. Rung: `escape: the present tests grade it`. Oracle: `ops/baselines/compile_connected.tsv`, unchanged. Fault-injection plan: drop the edges of struct expansions, and the comparison names them. {tier: standard} {after: 4.3}

## 5. Documentation and the check

- [ ] 5.1 `docs/agents/testing-tiers.md` says where links come from, how to declare a finder and how to read `--explain`; `packages/lagrange_resource/usage-rules` names `Lagrange.Discovery`. Verify with `mix openspec.check`. {no-behavior: documentation} {tier: standard} {after: 2.4}
- [ ] 5.2 Run `mix precommit`, `mix openspec.check` and `openspec validate build-one-dependency-graph-from-the-compiler --strict`; verify each exits 0. {no-behavior: the closing check} {tier: standard} {after: 5.1, 4.4, 3.2}
