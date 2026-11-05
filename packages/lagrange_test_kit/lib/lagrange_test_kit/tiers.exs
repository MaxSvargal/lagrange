defmodule LagrangeTestKit.Tiers.Generic do
  @moduledoc "The generic tiers (`testing/FR-031`), read by `LagrangeTestKit.Tiers` and `Ops.TierLanes`."

  @doc "The entries, one keyword list per tier."
  def entries do
    [
      [
        tag: :machine_global,
        needs: "the whole Postgres cluster to itself",
        turned_on:
          "on by default; excluded under `MIX_TEST_PARTITION` unless `LAGRANGE_MACHINE_GLOBAL=1`",
        probe: fn env ->
          env["LAGRANGE_MACHINE_GLOBAL"] == "1" or
            (env["MIX_TEST_PARTITION"] in [nil, ""] and
               env["LAGRANGE_TEST_SHARED_SERVER"] != "1")
        end
      ],
      [
        tag: :integration_docker,
        needs: "a Docker daemon",
        turned_on: "probed — `docker info` answers 0",
        probe: fn _env ->
          not is_nil(System.find_executable("docker")) and
            match?({_, 0}, System.cmd("docker", ["info"], stderr_to_stdout: true))
        end
      ],
      [
        tag: :integration_cli,
        needs: "the real agent CLI",
        turned_on: "`LAGRANGE_INTEGRATION_CLI=1`",
        switch: "LAGRANGE_INTEGRATION_CLI"
      ],
      [
        tag: :playwright,
        needs: "a browser driver AND the Chromium build that driver pins",
        turned_on:
          "probed (driver, then `browsers.json` against the registry) / `LAGRANGE_REQUIRE_BROWSER`",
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
        turned_on: "`LAGRANGE_A11Y=1`",
        switch: "LAGRANGE_A11Y"
      ],
      [
        tag: :record_golden,
        needs: "nothing outside the suite; it rewrites committed fixtures",
        turned_on: "`LAGRANGE_RECORD_GOLDEN=1`",
        switch: "LAGRANGE_RECORD_GOLDEN"
      ],
      [
        tag: :quarantine,
        needs: "nothing (it flips)",
        turned_on: "`--only quarantine`"
      ],
      [
        tag: :soak,
        needs: "nothing — time",
        turned_on: "`LAGRANGE_SOAK=1`",
        switch: "LAGRANGE_SOAK"
      ],
      [
        tag: :benchmark,
        needs: "a quiet machine: it asserts a wall-clock bound",
        turned_on: "`LAGRANGE_BENCHMARK=1`",
        switch: "LAGRANGE_BENCHMARK"
      ]
    ]
  end
end
