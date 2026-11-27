defmodule Mix.Tasks.Gatehouse.FlakeTest do
  @moduledoc "`mix gatehouse.flake` reproduces a flake under load (`testing/FR-1047`)."
  # Sync: node_global -- the load these tests start on the machine's CPUs would slow every async neighbour.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.Load

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  defp package!(dir, test_body) do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: []]
    end
    """)

    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")
    path = Path.join(dir, "test/fixture_test.exs")
    File.write!(path, test_body)
    path
  end

  # One load process: the fixtures need only one beside them, and the suite shares the machine.
  defp one_process, do: 1 / System.schedulers_online()

  defp steady do
    """
    defmodule SteadyTest do
      use ExUnit.Case, async: true

      test "adds" do
        assert 1 + 1 == 2
      end
    end
    """
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  defp alive(pids) do
    {out, _} = System.cmd("ps", ["-o", "pid=,stat=", "-p", Enum.join(pids, ",")])

    for line <- String.split(out, "\n", trim: true),
        [pid, stat] = String.split(line),
        not String.starts_with?(stat, "Z"),
        do: pid
  end

  # An OS process that is not this VM's child sends no message when it ends,
  # so this checks `ps` up to `tries` times, 50 ms apart.
  defp await_gone(pids, tries) do
    case alive(pids) do
      [] -> []
      left when tries <= 1 -> left
      _left -> receive after: (50 -> await_gone(pids, tries - 1))
    end
  end

  # protects: testing/FR-1047/S1 - a failure that appears only beside load is reported with its seed.
  # The fixture test is slow by the harness: it fails exactly when the flake task's load
  # processes run beside it, so no wall-clock budget or timing probe decides the outcome.
  @tag scenario: "testing/FR-1047/S1"
  test "a test that fails only when slow fails under load, with its seed", %{tmp_dir: dir} do
    path =
      package!(dir, """
      defmodule SlowTest do
        use ExUnit.Case, async: true

        test "runs only without load beside it" do
          {ps, 0} = System.cmd("ps", ["-axo", "command="])
          load = ps |> String.split("\\n") |> Enum.count(&(&1 =~ "gatehouse-flake-load"))
          assert load == 0
        end
      end
      """)

    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Gatehouse.Flake.run([path, "--repeat", "5", "--load", to_string(one_process())])
      end

    [_, failures] = Regex.run(~r/5 runs, (\d+) failures?/, error.message)
    assert String.to_integer(failures) >= 1

    failed = Enum.filter(shell_lines(), &(&1 =~ ~r/^run \d+\/5 .*failed/))
    assert failed != []
    for line <- failed, do: assert(line =~ ~r/seed \d+/)
    assert Enum.any?(failed, &(&1 =~ "runs only without load beside it"))
  end

  @tag scenario: "testing/FR-1047/S2"
  test "a steady test passes every run, each under its own seed", %{tmp_dir: dir} do
    path = package!(dir, steady())

    Mix.Tasks.Gatehouse.Flake.run([path, "--repeat", "5", "--load", to_string(one_process())])

    lines = shell_lines()
    spinners = round(System.schedulers_online() * one_process())
    assert Enum.any?(lines, &(&1 =~ "beside #{spinners} load processes"))
    assert Enum.any?(lines, &(&1 =~ "5 runs, 0 failures"))

    seeds =
      for line <- lines, [_, seed] <- [Regex.run(~r/^run \d+\/5 seed (\d+)/, line)], do: seed

    assert length(seeds) == 5
    assert length(Enum.uniq(seeds)) == 5
  end

  @tag scenario: "testing/FR-1047/S3"
  test "an interrupted run leaves no load process alive", %{tmp_dir: dir} do
    path = package!(dir, steady())
    parent = self()

    harness =
      spawn(fn ->
        Load.run(path, repeat: 5, load: one_process(), progress: &send(parent, {:progress, &1}))
      end)

    pids = receive do: ({:progress, {:load, pids}} -> pids)
    assert pids != []
    assert alive(pids) != []
    receive do: ({:progress, {:run, 2, _seed, _run}} -> :ok)

    Process.exit(harness, :kill)

    assert await_gone(pids, 200) == []
  end
end
