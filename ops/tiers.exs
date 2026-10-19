defmodule Ops.Tiers do
  @moduledoc "This product's tiers and where each generic tier runs (`testing/FR-031`)."

  @doc "The entries, one keyword list per tier."
  def entries do
    [
      [
        tag: :machine_global,
        runs_in: "`prepush` own lanes, `ci.yml` own shard, `nightly.yml` unsharded",
        lane: :own
      ],
      [
        tag: :integration_docker,
        runs_in: "both `ci.yml` suites, `nightly.yml`"
      ],
      [
        tag: :integration_cli,
        runs_in: "`mix test.live` on request; `nightly.yml` dispatch",
        lane: {:live, ["apps/axonn", "apps/axonn_web", "packages/axonn_model_access"]}
      ],
      [
        tag: :playwright,
        runs_in: "`prepush` web lane (required), `ci.yml` web job"
      ],
      [
        tag: :a11y,
        runs_in: "`prepush` web lane, `ci.yml` web job"
      ],
      [
        tag: :record_golden,
        runs_in: "`mix fix --golden` (`Ops.GoldenRepair`), its diff reviewed and committed"
      ],
      [
        tag: :soak,
        runs_in: "`prepush` web lane, `ci.yml` web job"
      ],
      [
        tag: :integration_caddy,
        needs: "a real Caddy admin socket",
        turned_on: "probed, after `docker compose --profile routing up -d`",
        runs_in:
          "`prepush` through `docker/run-routing-tests.sh` (`mix test.tiers`), `nightly.yml` routing job",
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
        runs_in: "`prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error`",
        switch: "AXONN_INTEGRATION_REFERENCE",
        lane: {:gate, ["apps/axonn"]}
      ],
      [
        tag: :stripe_live,
        needs:
          "Stripe test mode: a `sk_test_`/`rk_test_` `STRIPE_SECRET_KEY` in the repo-root `.env`",
        turned_on: "`AXONN_INTEGRATION_STRIPE=1`",
        runs_in:
          "`prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` when the secret is set",
        switch: "AXONN_INTEGRATION_STRIPE",
        lane: {:gate, ["apps/axonn"]}
      ],
      [
        tag: :linux_bind_mount,
        needs: "a bind mount that does not remap uids — Linux, not Docker Desktop's VM",
        turned_on: "probed — `:os.type()` is `{:unix, :linux}`",
        runs_in:
          "`prepush` tier lane on Linux only, `ci.yml` machine-global shard, `nightly.yml` unsharded",
        probe: fn _env -> :os.type() == {:unix, :linux} end,
        lane: {:gate, ["apps/axonn"]},
        lane_os: {:unix, :linux},
        lane_env: [{"AXONN_MACHINE_GLOBAL", "1"}]
      ],
      [
        tag: :production_host,
        needs: "the provisioned production host",
        turned_on:
          "probed — `/etc/axonn/production-host`, the file `ops/host/provision.sh` places",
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
        needs: "nothing; the test is known to flip",
        turned_on: "`--only quarantine`, by `mix test.quarantine`",
        runs_in: "`prepush` report-only step `test.quarantine`, which never fails a push",
        blocking: false,
        lane: {:report, :quarantined}
      ]
    ]
    |> Enum.map(&Keyword.merge([lane: nil, lane_os: nil, lane_env: []], &1))
  end
end
