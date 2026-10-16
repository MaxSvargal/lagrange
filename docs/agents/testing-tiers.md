# Test tiers

Read this when a test needs something this machine may lack (Docker, a
browser, the agent CLI, the network, a Linux host, time), or when adding or
moving a tier. The tier table is in [`testing.md`](testing.md).

`:soak` holds `AxonnWeb.Browser.StudioPreviewCanvasTest`'s two 36-stream
cases (`SC-010`, `FR-021`), 25.1 s of a 285.2 s `apps/axonn_web` run. It is
tiered because it is load-sensitive, and it runs on every push to `main` in
`prepush`'s web lane. The tag is earned by a workload with no shorter
equivalent, not by slowness: measure what the long run buys before reaching
for it. A soak test that fails only under the gate's own load is recorded as
a finding.

`:a11y` is required in `ci.yml`'s web job. It holds tab order and
keyboard and ARIA exposure; rendered-appearance checks were withdrawn.

`:playwright` needs the driver (`npm ci` against `package-lock.json`) and
the Chromium revision its `browsers.json` pins, installed in the
machine-wide registry. `mix assets.setup` installs both, and
`AxonnWeb.PlaywrightBrowsers` names a mismatch (wanted revision, revisions
present, registry path, install command) in the exclusion banner. With
`AXONN_REQUIRE_BROWSER` set, the mismatch raises instead.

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
* **One switch, not two.** `AXONN_INTEGRATION_CLI=1` un-excludes the tier
  and turns the model guard on.
* **Probe what runs, not what launches it.** When a dependency is pinned in
  two files, probe both.

⚠️ Export a credential (`export CLAUDE_CODE_OAUTH_TOKEN=...`), never inline
it on the command line: argv is world-readable through `ps`.
`CLAUDE_CODE_OAUTH_TOKEN` is the only name the platform reads, not
`ANTHROPIC_API_KEY`. (unenforced)
