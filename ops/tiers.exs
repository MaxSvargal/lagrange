defmodule Ops.Tiers do
  @moduledoc "This product's tiers and where each generic tier runs (`testing/FR-031`)."

  @doc "The entries, one keyword list per tier."
  def entries do
    [
      [
        tag: :machine_global,
        runs_in: "`prepush` own lanes",
        lane: :own
      ],
      [
        tag: :integration_docker,
        runs_in: "`prepush` suites"
      ],
      [
        tag: :integration_cli,
        runs_in: "`mix test.live` on request; the `live` gate, nightly",
        lane: {:live, ["apps/axonn", "apps/axonn_web", "packages/lagrange_model_access"]}
      ],
      [
        tag: :ameriabank,
        needs: "AmeriaBank's public test merchant and its `AMERIABANK_*` credentials in `.env`",
        turned_on: "`mix test.live`",
        runs_in: "`mix test.live` on request",
        lane: {:live, ["packages/lagrange_payments"]}
      ],
      [
        tag: :playwright,
        runs_in: "`prepush` web lane (required)"
      ],
      [
        tag: :a11y,
        runs_in: "`prepush` web lane"
      ],
      [
        tag: :record_golden,
        runs_in: "`mix fix --golden` (`Ops.GoldenRepair`), its diff reviewed and committed"
      ],
      [
        tag: :soak,
        runs_in: "`prepush` web lane"
      ],
      [
        tag: :integration_caddy,
        needs: "a real Caddy admin socket",
        turned_on: "probed, after `docker compose --profile routing up -d`",
        runs_in: "`prepush` through `docker/run-routing-tests.sh` (`mix test.tiers`)",
        probe: fn _env ->
          match?(
            {:ok, %File.Stat{type: :other}},
            File.stat(apply(Axonn.Routing.CaddyClient, :admin_socket, []))
          )
        end,
        lane: {:script, "docker/run-routing-tests.sh"}
      ],
      [
        tag: :integration_reference,
        needs: "the public internet",
        turned_on: "`AXONN_INTEGRATION_REFERENCE=1`",
        runs_in: "`prepush` tier lane (`mix test.tiers`)",
        switch: "AXONN_INTEGRATION_REFERENCE",
        lane: {:gate, ["apps/axonn"]}
      ],
      [
        tag: :linux_bind_mount,
        needs: "a bind mount that does not remap uids — Linux, not Docker Desktop's VM",
        turned_on: "probed — `:os.type()` is `{:unix, :linux}`",
        runs_in: "`prepush` tier lane on Linux only",
        probe: fn _env -> :os.type() == {:unix, :linux} end,
        lane: {:gate, ["apps/axonn"]},
        lane_os: {:unix, :linux},
        lane_env: [{"AXONN_MACHINE_GLOBAL", "1"}]
      ],
      [
        tag: :production_host,
        needs: "the provisioned production host",
        turned_on:
          "probed — `/etc/axonn/production-host`, the file the `platform` role places",
        runs_in: "`ops/host/graders.sh`, on the host",
        probe: fn _env -> File.regular?("/etc/axonn/production-host") end
      ],
      [
        tag: :network,
        needs: "hosts outside the run; no network guard",
        turned_on: "`AXONN_TEST_NETWORK=1`",
        runs_in: "by hand",
        switch: "AXONN_TEST_NETWORK"
      ],
      [
        tag: :model,
        needs: "a model provider; no network guard",
        turned_on: "`AXONN_TEST_MODEL=1`",
        runs_in: "by hand",
        switch: "AXONN_TEST_MODEL"
      ],
      [
        tag: :quarantine,
        needs: "nothing (it flips)",
        turned_on: "`--only quarantine`",
        runs_in: "`prepush` report-only step `test.quarantine`",
        blocking: false,
        lane: {:report, :quarantined}
      ]
    ]
    |> Enum.map(&Keyword.merge([lane: nil, lane_os: nil, lane_env: []], &1))
  end
end
