defmodule Gatehouse.DockerHealthTest do
  @moduledoc "`testing/FR-1076` S1 to S4: a broken Docker VM ends the gate as an environment failure."
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, DockerHealth, Gates, GitFixture, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024
  @read_only "Error response from daemon: mkdir /var/lib/docker/volumes/x: read-only file system"

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: Config.override(:docker_health_test_steps)
  end

  setup %{tmp_dir: dir} do
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:heavy_runs, 1)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: Gatehouse.DockerHealthTest.Gate]")
    on_exit(fn -> File.chmod(Path.join(dir, "_build"), 0o755) end)
    {:ok, dir: dir}
  end

  # A `docker` that logs each call and answers per argument: `info`, `volume
  # create`, `volume rm` and `volume ls` each a shell snippet.
  defp docker(dir, answers) do
    bin = Path.join(dir, "bin")
    log = Path.join(dir, "docker.log")
    File.mkdir_p!(bin)

    script = """
    #!/bin/sh
    echo "$*" >> #{log}
    case "$1 $2" in
      "info "*) #{Keyword.get(answers, :info, "exit 0")} ;;
      "volume create") #{Keyword.get(answers, :create, "echo \"$3\"; exit 0")} ;;
      "volume rm") #{Keyword.get(answers, :rm, "echo \"$3\"; exit 0")} ;;
      "volume ls") #{Keyword.get(answers, :ls, "exit 0")} ;;
    esac
    exit 0
    """

    File.write!(Path.join(bin, "docker"), script)
    File.chmod!(Path.join(bin, "docker"), 0o755)
    Config.put_scoped(:docker, Path.join(bin, "docker"))
    log
  end

  defp calls(log) do
    case File.read(log) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  # One test step that starts the lanes `DockerHealth.keep/1` leaves of a due
  # Docker lane and a due unit lane, then ends on a held line as
  # `Gatehouse.Tests.Lanes` does.
  defp lanes_step(started) do
    Config.put_scoped(:docker_health_test_steps, [
      %Step{
        name: "affected",
        fix: {:edit, "x"},
        run: fn _ ->
          for {_tag, lane} <- DockerHealth.keep(integration_docker: :docker, unit: :unit),
              do: Agent.update(started, &(&1 ++ [lane]))

          DockerHealth.raise_held!()
        end
      }
    ])
  end

  defp step(name, message) do
    Config.put_scoped(:docker_health_test_steps, [
      %Step{name: name, fix: {:edit, "x"}, run: fn _ -> {:error, message} end}
    ])
  end

  defp shell_output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> shell_output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  @tag scenario: "testing/FR-1076/S1"
  test "a read-only VM stops the Docker lanes, runs the unit lane and exits 75", %{dir: dir} do
    docker(dir, create: "echo '#{@read_only}' >&2; exit 1")
    {:ok, started} = Agent.start_link(fn -> [] end)
    lanes_step(started)

    assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) == {:shutdown, 75}

    output = shell_output()
    assert output =~ "environment: docker"
    assert output =~ "volume create"
    assert output =~ ~r/read-only file system/i
    assert output =~ ~r/affected\s+ENVIRONMENT/
    assert Agent.get(started, & &1) == [:unit]
  end

  @tag scenario: "testing/FR-1076/S1"
  test "a check that answers info alone would pass the read-only VM", %{dir: dir} do
    log = docker(dir, create: "echo '#{@read_only}' >&2; exit 1")

    assert {:environment, :docker, line} = DockerHealth.check()
    assert line =~ "`docker volume create gatehouse-probe-"
    assert Enum.any?(calls(log), &String.starts_with?(&1, "volume create"))
  end

  @tag scenario: "testing/FR-1076/S2"
  @tag timeout: 60_000
  test "a daemon that does not answer in time ends the check within 12 s", %{dir: dir} do
    docker(dir, info: "exec sleep 15")
    started = System.monotonic_time(:millisecond)

    assert {:environment, :docker, line} = DockerHealth.check()
    assert System.monotonic_time(:millisecond) - started < 12_000
    assert line =~ "`docker info`"
    assert line =~ "10 s"
  end

  @tag scenario: "testing/FR-1076/S3"
  test "a healthy daemon keeps the Docker lane and leaves no probe volume", %{dir: dir} do
    log = docker(dir, [])

    assert DockerHealth.keep(integration_docker: :docker, unit: :unit) ==
             [integration_docker: :docker, unit: :unit]

    assert DockerHealth.release() == nil

    created = for "volume create " <> name <- calls(log), do: name
    removed = for "volume rm " <> name <- calls(log), do: name
    assert [_probe] = created
    assert created -- removed == []
  end

  @tag scenario: "testing/FR-1076/S3"
  test "a probe volume a killed run left is removed by its prefix", %{dir: dir} do
    log = docker(dir, ls: "echo gatehouse-probe-1; echo other; exit 0")

    assert DockerHealth.check() == :ok
    assert "volume rm gatehouse-probe-1" in calls(log)
    refute "volume rm other" in calls(log)
  end

  @tag scenario: "testing/FR-1076/S3"
  test "no Docker lane due runs no check", %{dir: dir} do
    log = docker(dir, create: "exit 1")

    assert DockerHealth.keep(unit: :unit) == [unit: :unit]
    assert calls(log) == []
  end

  @tag scenario: "testing/FR-1076/S4"
  test "a step's read-only failure with a Docker signature reads ENVIRONMENT, kind docker", %{
    dir: dir
  } do
    docker(dir, create: "echo '#{@read_only}' >&2; exit 1")
    step("containers", "docker: " <> @read_only)

    assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) == {:shutdown, 75}
    assert shell_output() =~ ~r/containers\s+ENVIRONMENT.*docker/
  end

  @tag scenario: "testing/FR-1076/S4"
  test "the same output stays FAILED while the volume probe passes", %{dir: dir} do
    docker(dir, [])
    step("containers", "docker: " <> @read_only)

    assert_raise Mix.Error, fn -> Gates.main(:precommit, [gates: Gate], free: 40 * @gib) end
    assert shell_output() =~ ~r/containers\s+FAILED/
  end

  @tag scenario: "testing/FR-1076/S4"
  test "a host read-only failure with no Docker signature stays kind read-only", %{dir: dir} do
    docker(dir, create: "echo '#{@read_only}' >&2; exit 1")
    File.mkdir_p!(Path.join(dir, "_build"))
    File.chmod!(Path.join(dir, "_build"), 0o555)
    step("build", "mkdir: /x: Read-only file system")

    unless File.write(Path.join([dir, "_build", "probe"]), "x") == :ok do
      assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) ==
               {:shutdown, 75}

      output = shell_output()
      assert output =~ ~r/build\s+ENVIRONMENT.*read-only/
      refute output =~ ~r/build\s+ENVIRONMENT.*docker/
    end
  end
end
