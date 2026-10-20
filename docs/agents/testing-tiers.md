# Test tiers

Read this when a test needs something this machine may lack (Docker, a
browser, the agent CLI, the network, a Linux host, time), or when adding or
moving a tier. The tier table is in [`testing.md`](testing.md).

A tier is one registry entry with one switch or probe: the kit's
`tiers.exs`, or `ops/tiers.exs` for this product's tiers and where each
runs. A suite names its tiers in `Axonn.TestKit.start(tiers: ...)`.

`:soak` holds `AxonnWeb.Browser.StudioPreviewCanvasTest`'s two 36-stream
cases (`SC-010`, `FR-021`), 25.1 s of a 285.2 s `apps/axonn_web` run. It is
tiered because it is load-sensitive. The tag is earned by a workload with no
shorter equivalent, not by slowness: measure what the long run buys before
reaching for it. A soak test that fails only under the gate's own load is
recorded as a finding.

`:a11y` holds tab order and keyboard and ARIA exposure; rendered-appearance
checks were withdrawn.

`:playwright` needs the driver (`npm ci` against `package-lock.json`) and
the Chromium revision its `browsers.json` pins, installed in the
machine-wide registry. `mix assets.setup` installs both, and
`AxonnWeb.PlaywrightBrowsers` names a mismatch (revisions wanted and
present, registry path, install command) in the exclusion banner. With
`AXONN_REQUIRE_BROWSER` set, the mismatch raises instead.

A smoke journey (`apps/axonn_web/test/axonn_web/journeys/*_smoke_test.exs`)
holds only the journey kit's verbs, no `def` (`verification/FR-061`), and
passes both under LiveViewTest and in the browser; `smoke.ceiling` counts
them. A flow the verbs cannot express, such as a canvas drag, a frame or a
live reload, is not a smoke journey. A core one goes to the browser tier,
`apps/axonn_web/test/axonn_web/browser/`, as a `use AxonnWeb.Journey,
browser: true` module whose acts drive the page. Any other goes to a module
test of its context.

A generated app's tests (`Axonn.TestKit.GeneratedApp`) resolve their
dependencies offline from the run's cache (`testing/FR-042`): one directory
per lockfile hash under `$AXONN_GENERATED_DEPS` (default
`$TMPDIR/axonn-generated-deps`), copied into each app with `HEX_OFFLINE=1`.
`mix prepush` fills it before the machine-global lanes start;
`mix test.generated_deps` fills it by hand, with the network up. A lockfile
with no cache gets one built from this checkout's `deps`, fetching only what
they lack; a fill that fails names the lockfile hash and that task. Only
`test_support/generated_app_registry_test.exs` fetches from the registry
(`deps: :fetch`), in `:integration_reference`. `mix ash.codegen` inside an
app runs under the `:ash_codegen` share in `test/shares.exs`. The hosting
docker tests build on `MaterializedSandbox.offline_image/0`, built once per
bake digest; each file keeps one `:cold_image` test that builds it fresh.

## Writing a tier's switch

* **Probe, do not assume.** Probe the dependency and exclude the tier, so a
  run without it reports honestly instead of failing on an absence it never
  claimed to test. (unenforced)
* **Call `System.find_executable/1` first.** `System.cmd/3` raises
  `ErlangError :enoent` for a missing binary, and from `test_helper.exs`
  that stops every test in the app.
* **A missing dependency must not take down runs that never use it.** The
  agent-CLI guard is off only in `config/test.exs`, and only when the run has
  not asked for the tier; tests that need the binary call
  `System.find_executable/1` themselves. (unenforced)
* **Probe what runs, not what launches it.** When a dependency is pinned in
  two files, probe both.

⚠️ Export a credential (`export CLAUDE_CODE_OAUTH_TOKEN=...`), never inline
it on the command line: argv is world-readable through `ps`.
`CLAUDE_CODE_OAUTH_TOKEN` is the only name the platform reads, not
`ANTHROPIC_API_KEY`. (unenforced)
