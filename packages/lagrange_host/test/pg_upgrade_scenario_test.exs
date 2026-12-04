defmodule LagrangeHost.PgUpgradeScenarioTest do
  @moduledoc """
  `deployment/FR-031`: `pg-upgrade.sh` against real PostgreSQL 17 clusters in
  `priv/molecule/Dockerfile.pg-upgrade`, run once by `priv/molecule/pg-upgrade-scenario.sh`
  on a release `release.sh build` assembled with the generated playbook.
  """
  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: 900_000

  @priv Path.expand("../priv", __DIR__)
  @framework Path.expand("../../..", __DIR__)
  @image "lagrange-pg-upgrade-test"
  @sha String.duplicate("d", 40)

  defp put(path, body, mode \\ 0o644) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, mode)
  end

  defp release(root) do
    product = Path.join(root, "product")
    ansible = Path.join(product, "ops/ansible")
    dirs = LagrangeHost.Playbook.package_dirs()

    roles_path =
      Enum.map_join(
        dirs,
        ":",
        &"../../packages/#{Path.basename(Path.expand("../../..", &1))}/priv/ansible/roles"
      )

    put(Path.join(product, "ops/host.exs"), inspect(%{release: "demo"}))
    for sub <- ~w(ops/host ops/caddy), do: File.mkdir_p!(Path.join(product, sub))
    put(Path.join(product, "mix.exs"), "")
    put(Path.join(product, "mise.toml"), "")
    put(Path.join(root, "none.env"), "")

    put(Path.join(ansible, "ansible.cfg"), """
    [defaults]
    inventory = inventory/hosts.yml
    roles_path = roles:#{roles_path}
    interpreter_python = auto_silent
    retry_files_enabled = False
    """)

    put(Path.join(ansible, "inventory/hosts.yml"), """
    all:
      children:
        platform:
          hosts:
            demo-host:
              ansible_host: 127.0.0.1
    """)

    put(Path.join(ansible, "inventory/group_vars/all/main.yml"), """
    lagrange_release_name: demo
    lagrange_repo_root: "{{ playbook_dir }}/../.."
    """)

    pins = LagrangeHost.Playbook.pins(File.read!(Path.join(@framework, "services.env")))
    config = LagrangeHost.load(product)
    files = LagrangeHost.Playbook.derive(config, product, [], dirs, pins)
    :ok = LagrangeHost.Playbook.write(ansible, files)

    stubs = Path.join(root, "stubs")
    put(Path.join(stubs, "git"), "#!/bin/sh\necho #{@sha}\n", 0o755)

    put(
      Path.join(stubs, "mix"),
      """
      #!/bin/sh
      [ "$1" = release ] || { [ "$1" = help ] && exit 1; exit 0; }
      mkdir -p "$5/bin"
      printf '#!/bin/sh\\n' >"$5/bin/$2"
      chmod +x "$5/bin/$2"
      printf %s "$LAGRANGE_RELEASE_COMMIT" >"$5/COMMIT"
      """,
      0o755
    )

    {out, status} =
      System.cmd("bash", [Path.join(@priv, "bin/release.sh"), "build", @sha],
        cd: product,
        stderr_to_stdout: true,
        env: [
          {"PATH", stubs <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_ROOT", Path.join(root, "opt")},
          {"LAGRANGE_RELEASE", "demo"},
          {"LAGRANGE_PRODUCT_ENV", Path.join(root, "none.env")},
          {"LAGRANGE_CGROUP_ROOT", Path.join(root, "cgroup")}
        ]
      )

    assert status == 0, out
    Path.join([root, "opt/releases", @sha])
  end

  setup_all do
    root = Path.expand("../tmp/#{inspect(__MODULE__)}", __DIR__)
    File.rm_rf!(root)
    release = release(root)

    {out, code} =
      Gatehouse.HeavyRun.turn("pg_upgrade scenario", fn ->
        services = File.read!(Path.join(@framework, "services.env"))

        build_args =
          for name <- ~w(POSTGRES_APT PGVECTOR_APT) do
            [_, value] = Regex.run(~r/^LAGRANGE_#{name}=(\S+)$/m, services)
            ["--build-arg", "#{name}=#{value}"]
          end

        {out, code} =
          System.cmd(
            "docker",
            ~w(build -q -t #{@image}) ++
              List.flatten(build_args) ++
              ~w(-f #{@priv}/molecule/Dockerfile.pg-upgrade #{@priv}/ansible),
            stderr_to_stdout: true
          )

        assert code == 0, out

        System.cmd(
          "docker",
          [
            "run",
            "--rm",
            "--network",
            "none",
            "-v",
            "#{@priv}/bin:/ops:ro",
            "-v",
            "#{@priv}/molecule/pg-upgrade-scenario.sh:/scenario.sh:ro",
            "-v",
            "#{release}:/release:ro",
            @image,
            "bash",
            "/scenario.sh"
          ],
          stderr_to_stdout: true
        )
      end)

    assert code == 0, out

    facts =
      for "fact " <> fact <- String.split(out, "\n"), into: %{} do
        [key, value] = String.split(fact, "=", parts: 2)
        {key, value}
      end

    {:ok, facts: facts, log: out}
  end

  @tag subject: "deployment/FR-031/S1"
  test "a check changes nothing", %{facts: facts, log: log} do
    assert facts["check_exit"] == "0", log
    assert facts["check_clusters"] == "17/platform:5432:online,17/tenants:5433:online"
    assert facts["check_dumps"] == "0"
  end

  @tag subject: "deployment/FR-204/S5"
  test "the restart order reads the ledger's other products, before Caddy", %{facts: facts} do
    assert facts["restart_order"] ==
             "pgbouncer.service demo@a.service demo@b.service demo-ready.service " <>
               "shop@a.service shop@b.service shop-ready.service caddy.service"
  end

  @tag subject: ["deployment/FR-031/S2", "deployment/FR-1525/S2"]
  test "an upgrade keeps the data and the ports, and converges the host with the release's playbook",
       %{facts: facts, log: log} do
    assert facts["apply_exit"] == "0", log
    assert facts["apply_clusters"] == "18/platform:5432:online,18/tenants:5433:online"
    assert facts["platform_rows"] == "1000"
    assert facts["sandbox_vector"] == "[1,2,3]"
    assert facts["new_database_vector"] == "1"
    assert facts["apply_dumps"] == "2"
    assert facts["readable_dumps"] == "2"

    assert facts["provision"] ==
             "--limit platform --connection=local site.yml -e lagrange_pg_version=18 --tags databases,release_env,unit_hardening"

    assert facts["provision_hosts"] == "1", log
    assert facts["provision_pin_errors"] == "0", log
    assert facts["old_server_package"] == "0"
    assert facts["old_client_package"] == "0"
    assert facts["platform_citext_current"] == "t"
  end

  @tag subject: "deployment/FR-031/S3"
  test "a second run changes nothing", %{facts: facts, log: log} do
    assert facts["rerun_exit"] == "0", log
    assert facts["rerun_nothing"] == "1"
    assert facts["rerun_dumps"] == "2"
    assert facts["rerun_provision"] == "1"
  end

  @tag subject: "deployment/FR-031/S4"
  test "a host on the new major gets its extensions updated without a stop", %{
    facts: facts,
    log: log
  } do
    assert facts["converge_exit"] == "0", log
    assert facts["converge_citext_current"] == "t"
    assert facts["converge_dumps"] == "2"
    assert facts["converge_provision"] == "1"
  end
end
