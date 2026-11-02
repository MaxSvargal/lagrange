defmodule Ops.TierLanesTest do
  # Sync: it puts a fake docker on the node's path.
  use ExUnit.Case, async: false

  @moduletag :tmp_dir
  @root Path.expand("../..", __DIR__)
  @suites ["packages/lagrange_host", "packages/lagrange_browser", "ops"]

  defp docker_answering(dir, status) do
    File.write!(Path.join(dir, "docker"), "#!/bin/sh\nexit #{status}\n")
    File.chmod!(Path.join(dir, "docker"), 0o755)
    previous = System.get_env("PATH")
    System.put_env("PATH", dir <> ":" <> previous)
    on_exit(fn -> System.put_env("PATH", previous) end)
  end

  @tag subject: "testing/FR-936/S1"
  test "testing/FR-936/S1 each suite with a Docker lane holds the tag back in its helper" do
    for suite <- @suites do
      helper = File.read!(Path.join([@root, suite, "test/test_helper.exs"]))
      assert helper =~ "exclude: [:integration_docker]", "#{suite} runs containers by default"
    end
  end

  @tag subject: "testing/FR-936/S2"
  test "testing/FR-936/S2 affected lanes hold the tier back and the gate names a lane per suite" do
    assert "integration_docker" in Ops.Lanes.held_tags()

    lanes = for {:integration_docker, lane} <- Ops.TierLanes.gate([]), do: lane
    assert Enum.map(lanes, &elem(&1, 1)) == @suites
    assert Enum.all?(lanes, &(elem(&1, 2) == ["--only", "integration_docker"]))

    molecule = "packages/lagrange_host/test/host_wide_names_test.exs"
    plain = "packages/lagrange_host/test/host_logs_test.exs"

    assert Ops.TierLanes.held(@root, [molecule, plain]) == %{molecule => :integration_docker}
  end

  @tag subject: "testing/FR-936/S3"
  test "testing/FR-936/S3 a probe answering no takes the tier's lanes out and says so", %{
    tmp_dir: dir
  } do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    docker_answering(dir, 1)

    assert Ops.TierLanes.off([:integration_docker]) == [:integration_docker]
    lanes = Ops.Lanes.due_tiers()

    refute Enum.any?(lanes, fn {name, _dir, _args, _env} -> name =~ "integration_docker" end)
    assert_received {:mix_shell, :info, ["integration_docker: not run" <> _]}
  end

  @tag subject: "testing/FR-936/S3"
  test "testing/FR-936/S3 a probe answering yes keeps them", %{tmp_dir: dir} do
    docker_answering(dir, 0)

    assert Ops.TierLanes.off([:integration_docker]) == []
  end
end
