defmodule Ops.Tiers do
  @moduledoc """
  Where each generic tier runs in this repository (`testing/FR-031`). A tier
  with a gate lane names, for each lane directory, the files outside the
  Elixir closure its tests read, or `:all` (`testing/FR-1041`), or
  `{:scenario, fallback}` for Molecule files that key over their own
  scenario's inputs (`testing/FR-1072`). A tier's
  `preflight:` runs before its first lane and starts no container
  (`testing/FR-1074`).
  """

  # The playbook's syntax check and the scenario renders, before Molecule.
  @host_preflight [
    {"packages/lagrange_host",
     {:tests, ["test/host_declaration_test.exs", "test/*render*_test.exs"]}}
  ]

  @doc "The entries, one keyword list per tier."
  def entries do
    [
      [tag: :machine_global, runs_in: "`prepush` package suites"],
      [
        tag: :integration_docker,
        turned_on: "`--only integration_docker`; `mix test.tiers` where `docker info` answers 0",
        runs_in:
          "`mix test.tiers` and the loop host's nightly proof; a plain `mix test`, `mix test.affected` and `prepush` hold it back",
        lane: {:tiers, ["packages/lagrange_host", "packages/lagrange_browser", "ops"]},
        lane_env: [{"GATEHOUSE_DOCKER_SCENARIO_GIB", "2"}],
        inputs: %{
          # A Molecule file keys over its scenario's inputs; any other file over all of these.
          "packages/lagrange_host" =>
            {:scenario,
             [
               "packages/lagrange_host/priv/ansible/**",
               "packages/lagrange_host/priv/molecule/**",
               "packages/lagrange_host/priv/bin/**",
               "services.env"
             ]},
          "packages/lagrange_browser" => ["packages/lagrange_browser/priv/**"],
          "ops" => [
            "packages/lagrange_host/priv/ansible/roles/**",
            "packages/lagrange_host/priv/molecule/**",
            "packages/lagrange_billing/**",
            "ops/test/support/platform_laws_fixture/**"
          ]
        },
        preflight: %{"packages/lagrange_host" => @host_preflight, "ops" => @host_preflight}
      ],
      [
        tag: :local_play,
        needs: "Ansible through `LagrangeHost.LocalPlay` in a scratch directory",
        turned_on:
          "`--only local_play`; `mix test.tiers` when `packages/lagrange_host/priv/**` or the lane package's `priv/**` changed, except on a converged host",
        runs_in:
          "`mix test.tiers`; a plain `mix test`, `mix test.affected` and `prepush` hold it back",
        lane:
          {:tiers,
           [
             "packages/lagrange_host",
             "packages/lagrange_hosting",
             "packages/lagrange_model_access"
           ]},
        inputs: %{
          "packages/lagrange_host" => ["packages/lagrange_host/priv/**"],
          "packages/lagrange_hosting" => [
            "packages/lagrange_host/priv/**",
            "packages/lagrange_hosting/priv/**"
          ],
          "packages/lagrange_model_access" => [
            "packages/lagrange_host/priv/**",
            "packages/lagrange_model_access/priv/**"
          ]
        },
        probe: fn _env ->
          not File.exists?(apply(LagrangeHost.Config, :converged_marker, []))
        end
      ],
      [
        tag: :topology_container,
        needs: "a Docker daemon; the loop_host Molecule scenario with the loop's topology checks",
        turned_on: "`LAGRANGE_TOPOLOGY_CONTAINER=1` with `mix test.tiers`",
        runs_in:
          "the loop host's nightly proof; a plain `mix test`, `mix test.affected` and `prepush` hold it back",
        lane: {:tiers, ["packages/lagrange_host"]},
        inputs: %{
          "packages/lagrange_host" =>
            {:scenario,
             [
               "packages/lagrange_host/priv/ansible/**",
               "packages/lagrange_host/priv/molecule/**",
               "packages/lagrange_host/priv/bin/**",
               "services.env"
             ]}
        },
        probe: fn env -> env["LAGRANGE_TOPOLOGY_CONTAINER"] in ["1", "true"] end
      ],
      [
        tag: :integration_vm,
        needs: "a KVM check host over ssh, with qemu and cloud-image-utils, for fresh Ubuntu VMs",
        turned_on: "`LAGRANGE_CHECK_HOST=<user@host>`",
        runs_in:
          "`LAGRANGE_TEST_SILENCE_MS=3600000 mix test --only integration_vm` on request, a converge being silent for longer than the watchdog's default; a plain `mix test`, `mix test.affected` and `prepush` hold it back",
        probe: fn env -> env["LAGRANGE_CHECK_HOST"] not in [nil, ""] end
      ],
      [
        tag: :integration_cli,
        runs_in: "`mix test.live` on request; the `live` gate",
        lane: {:live, ["packages/lagrange_model_access", "ops"]}
      ],
      [
        tag: :integration_caddy,
        needs: "a real Caddy admin socket",
        turned_on: "probed",
        runs_in: "a product's routing lane, where Caddy runs",
        probe: fn _env ->
          match?(
            {:ok, %File.Stat{type: :other}},
            File.stat(apply(Lagrange.Hosting.Routing.CaddyClient, :admin_socket, []))
          )
        end
      ],
      [
        tag: :systemd,
        needs: "a systemd user manager `systemctl --user` reaches, as on the loop host",
        turned_on: "probed",
        runs_in: "the loop package's suite on a host with a user manager",
        probe: fn _env ->
          exe = System.find_executable("systemctl")

          exe != nil and
            match?(
              {_, 0},
              System.cmd(exe, ["--user", "show-environment"], stderr_to_stdout: true)
            )
        end
      ],
      [
        tag: :ameriabank,
        needs: "AmeriaBank's public test merchant and its `AMERIABANK_*` credentials in `.env`",
        turned_on: "`mix test.live`",
        runs_in: "`mix test.live` on request",
        lane: {:live, ["packages/lagrange_payments"]}
      ],
      [
        tag: :tochka,
        needs: "Tochka Bank's public sandbox, reached over the network",
        turned_on: "`mix test.live`",
        runs_in: "`mix test.live` on request",
        lane: {:live, ["packages/lagrange_payments"]}
      ],
      [
        tag: :benchmark,
        runs_in: "`mix test.live` on request",
        lane:
          {:live,
           [
             "packages/gatehouse",
             "packages/lagrange_engine",
             "packages/lagrange_kernel",
             "packages/lagrange_loop"
           ]}
      ],
      [
        tag: :gateway_wire,
        needs: "the network, the first time a ref in `ops/baselines/gateway_wire.tsv` is built",
        turned_on: "`LAGRANGE_GATEWAY_WIRE=1`",
        switch: "LAGRANGE_GATEWAY_WIRE",
        runs_in: "`prepush` tier lanes; a plain `mix test` and `mix test.affected` hold it back",
        lane: {:gate, ["packages/lagrange_hosting"]},
        inputs: %{"packages/lagrange_hosting" => ["ops/baselines/gateway_wire.tsv"]}
      ],
      [
        tag: :quarantine,
        needs: "nothing (it flips)",
        turned_on: "`--only quarantine`",
        runs_in: "`prepush` report-only step `test.quarantine`",
        blocking: false,
        lane: {:report, :quarantined}
      ],
      [tag: :playwright, runs_in: "a product's web lane"],
      [tag: :a11y, runs_in: "a product's web lane"],
      [
        tag: :record_golden,
        runs_in: "a product's `mix fix --golden`, its diff reviewed and committed"
      ],
      [tag: :soak, runs_in: "a product's web lane"]
    ]
    |> Enum.map(&Keyword.merge([lane: nil, lane_os: nil, lane_env: []], &1))
  end
end
