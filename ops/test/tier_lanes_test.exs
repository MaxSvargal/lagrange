defmodule Ops.TierLanesTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @root Path.expand("../..", __DIR__)
  @suites ["packages/lagrange_host", "packages/lagrange_browser", "ops"]

  defp with_docker_answering(dir, status, script, env \\ []) do
    File.write!(Path.join(dir, "docker"), "#!/bin/sh\nexit #{status}\n")
    File.chmod!(Path.join(dir, "docker"), 0o755)
    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd(
      "elixir",
      paths ++ ["-e", "Application.ensure_all_started(:mix)\n" <> script],
      env: [{"PATH", dir <> ":" <> System.get_env("PATH")} | env],
      stderr_to_stdout: true
    )
  end

  @tag subject: "testing/FR-936/S1"
  test "testing/FR-936/S1 each suite with a Docker lane holds the tag back in its helper" do
    for suite <- @suites do
      helper = File.read!(Path.join([@root, suite, "test/test_helper.exs"]))

      assert helper =~ ~r/exclude: \[[^\]]*:integration_docker\b/,
             "#{suite} runs containers by default"
    end
  end

  @tag subject: "testing/FR-936/S2"
  test "testing/FR-936/S2 affected lanes and the gate hold the tier back, test.tiers names a lane per suite" do
    assert "integration_docker" in Ops.Lanes.held_tags()
    assert for({:integration_docker, lane} <- LagrangeTestKit.Lanes.gate([]), do: lane) == []

    lanes = for {:integration_docker, lane} <- LagrangeTestKit.Lanes.tiers([]), do: lane
    assert Enum.map(lanes, &elem(&1, 1)) == @suites
    assert Enum.all?(lanes, &(elem(&1, 2) == ["--only", "integration_docker"]))

    molecule = "packages/lagrange_host/test/host_wide_names_test.exs"
    plain = "packages/lagrange_host/test/host_logs_test.exs"

    assert LagrangeTestKit.Lanes.held(@root, [molecule, plain]) == %{
             molecule => :integration_docker
           }
  end

  test "the gateway wire tier is one hosting lane with its switch on, held from plain runs" do
    assert "gateway_wire" in Ops.Lanes.held_tags()

    assert [{"tier-gateway_wire-hosting", "packages/lagrange_hosting", args, env}] =
             for({:gateway_wire, lane} <- LagrangeTestKit.Lanes.gate([]), do: lane)

    assert args == ["--only", "gateway_wire"]
    assert {"LAGRANGE_GATEWAY_WIRE", "1"} in env

    peer = "packages/lagrange_hosting/test/lagrange/hosting/gateway_wire_versions_test.exs"
    plain = "packages/lagrange_hosting/test/lagrange/hosting/gateway_wire_test.exs"
    assert LagrangeTestKit.Lanes.held(@root, [peer, plain]) == %{peer => :gateway_wire}
  end

  # guards: the probe check ran every tier's due lanes in a fresh node, a whole-tree graph
  # built cold; on a loaded host that walk ran for minutes past the test timeout. With the
  # tier's own lanes only and its probe answering no, no graph is built.
  @tag subject: "testing/FR-936/S3"
  test "testing/FR-936/S3 a probe answering no takes the tier's lanes out and says so", %{
    tmp_dir: dir
  } do
    {output, 0} =
      with_docker_answering(dir, 1, """
      IO.inspect(LagrangeTestKit.Lanes.off([:integration_docker]), label: "off")
      docker = fn env -> for {:integration_docker, _} = row <- LagrangeTestKit.Lanes.tiers(env), do: row end
      names = for {name, _dir, _args, _env} <- Ops.Lanes.due_tiers(docker), do: name
      IO.inspect(Enum.filter(names, &(&1 =~ "integration_docker")), label: "docker lanes")
      IO.inspect(:code.is_loaded(Gatehouse.Tests.Closure) != false, label: "graph built")
      """)

    assert output =~ "off: [:integration_docker]"
    assert output =~ "integration_docker: not run"
    assert output =~ "docker lanes: []"
    assert output =~ "graph built: false"
  end

  @tag subject: "testing/FR-936/S3"
  test "testing/FR-936/S3 a probe answering yes keeps them", %{tmp_dir: dir} do
    {output, 0} =
      with_docker_answering(dir, 0, """
      IO.inspect(LagrangeTestKit.Lanes.off([:integration_docker]), label: "off")
      """)

    assert output =~ "off: []"
  end

  test "local_play is off where the host's converged marker exists", %{tmp_dir: dir} do
    marker = Path.join(dir, "host-converged")

    script = """
    Application.put_env(:lagrange_host, :converged_marker, #{inspect(marker)})
    IO.inspect(LagrangeTestKit.Lanes.off([:local_play]), label: "off")
    """

    assert {output, 0} = with_docker_answering(dir, 0, script)
    assert output =~ "off: []"

    File.write!(marker, "")
    assert {output, 0} = with_docker_answering(dir, 0, script)
    assert output =~ "off: [:local_play]"
  end

  test "the topology suite's container variant is one host lane, run when its variable is set",
       %{tmp_dir: dir} do
    assert [{"tier-topology_container-host", "packages/lagrange_host", args, _env}] =
             for({:topology_container, lane} <- LagrangeTestKit.Lanes.tiers([]), do: lane)

    assert args == ["--only", "topology_container"]
    assert "topology_container" in Ops.Lanes.held_tags()

    script = """
    IO.inspect(LagrangeTestKit.Lanes.off([:topology_container]), label: "off")
    """

    assert {output, 0} = with_docker_answering(dir, 0, script)
    assert output =~ "off: [:topology_container]"

    assert {output, 0} =
             with_docker_answering(dir, 0, script, [{"LAGRANGE_TOPOLOGY_CONTAINER", "1"}])

    assert output =~ "off: []"
  end
end
