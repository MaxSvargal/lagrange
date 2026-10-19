[
  [
    tag: :machine_global,
    needs: "the whole Postgres cluster to itself",
    turned_on: "on by default; excluded under `MIX_TEST_PARTITION` unless `AXONN_MACHINE_GLOBAL=1`",
    runs_in: "`prepush` own lanes, `ci.yml` own shard, `nightly.yml` unsharded",
    probe: fn env ->
      env["AXONN_MACHINE_GLOBAL"] == "1" or
        (env["MIX_TEST_PARTITION"] in [nil, ""] and env["AXONN_TEST_SHARED_SERVER"] != "1")
    end,
    lane: :own
  ],
  [
    tag: :integration_docker,
    needs: "a Docker daemon",
    turned_on: "probed — `docker info` answers 0",
    runs_in: "both `ci.yml` suites, `nightly.yml`",
    probe: fn _env ->
      not is_nil(System.find_executable("docker")) and
        match?({_, 0}, System.cmd("docker", ["info"], stderr_to_stdout: true))
    end
  ],
  [
    tag: :integration_cli,
    needs: "the real agent CLI",
    turned_on: "`AXONN_INTEGRATION_CLI=1`",
    runs_in: "`mix test.live` on request; `nightly.yml` dispatch",
    switch: "AXONN_INTEGRATION_CLI",
    lane: {:live, ["apps/axonn", "apps/axonn_web", "packages/axonn_model_access"]}
  ],
  [
    tag: :playwright,
    needs: "a browser driver AND the Chromium build that driver pins",
    turned_on:
      "probed (driver, then `browsers.json` against the registry) / `AXONN_REQUIRE_BROWSER`",
    runs_in: "`prepush` web lane (required), `ci.yml` web job",
    probe: fn _env ->
      playwright = Application.get_env(:phoenix_test, :playwright, [])

      case playwright[:assets_dir] do
        nil -> false
        dir -> File.exists?(Path.join([dir, "node_modules", "playwright", "cli.js"]))
      end
    end
  ],
  [
    tag: :a11y,
    needs: "a browser driver",
    turned_on: "`AXONN_A11Y=1`",
    runs_in: "`prepush` web lane, `ci.yml` web job",
    switch: "AXONN_A11Y"
  ],
  [
    tag: :record_golden,
    needs: "nothing outside the suite; it rewrites committed fixtures",
    turned_on: "`AXONN_RECORD_GOLDEN=1`",
    runs_in:
      "no job: run by hand to re-record the golden set, its output reviewed and committed",
    switch: "AXONN_RECORD_GOLDEN"
  ],
  [
    tag: :soak,
    needs: "nothing — time",
    turned_on: "`AXONN_SOAK=1`",
    runs_in: "`prepush` web lane, `ci.yml` web job",
    switch: "AXONN_SOAK"
  ]
]
