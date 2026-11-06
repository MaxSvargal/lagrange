defmodule Mix.Tasks.Gatehouse.FlakeTest do
  @moduledoc "`mix gatehouse.flake` reproduces a flake under load (`testing/FR-1047`)."
  # Sync: the machine's CPUs -- the load these tests start would slow every async neighbour.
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

  # The iterations of `work/1` that take about 50 ms on this machine now.
  defp iterations_for_50_ms do
    probe = 200_000
    micros = Enum.min(for _ <- 1..3, do: elem(:timer.tc(fn -> work(probe) end), 0))
    max(div(probe * 50_000, max(micros, 1)), probe)
  end

  defp work(n), do: Enum.reduce(1..n, 0, fn i, acc -> rem(acc + i * i, 1_000_003) end)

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

  @tag scenario: "testing/FR-1047/S1"
  test "a test that fails only when slow fails under load, with its seed", %{tmp_dir: dir} do
    n = iterations_for_50_ms()

    path =
      package!(dir, """
      defmodule SlowTest do
        use ExUnit.Case, async: true

        test "a 50 ms computation finishes within 60 ms" do
          {micros, _} =
            :timer.tc(fn ->
              Enum.reduce(1..#{n}, 0, fn i, acc -> rem(acc + i * i, 1_000_003) end)
            end)

          assert micros < 60_000
        end
      end
      """)

    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Gatehouse.Flake.run([path, "--repeat", "5", "--load", "4"])
      end

    [_, failures] = Regex.run(~r/5 runs, (\d+) failures?/, error.message)
    assert String.to_integer(failures) >= 1

    failed = Enum.filter(shell_lines(), &(&1 =~ ~r/^run \d+\/5 .*failed/))
    assert failed != []
    for line <- failed, do: assert(line =~ ~r/seed \d+/)
    assert Enum.any?(failed, &(&1 =~ "a 50 ms computation finishes within 60 ms"))
  end

  @tag scenario: "testing/FR-1047/S2"
  test "a steady test passes every run, each under its own seed", %{tmp_dir: dir} do
    path = package!(dir, steady())

    Mix.Tasks.Gatehouse.Flake.run([path, "--repeat", "5", "--load", "0.5"])

    lines = shell_lines()
    spinners = round(System.schedulers_online() * 0.5)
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
        Load.run(path, repeat: 5, load: 4, progress: &send(parent, {:progress, &1}))
      end)

    pids = receive do: ({:progress, {:load, pids}} -> pids)
    assert pids != []
    assert alive(pids) != []
    receive do: ({:progress, {:run, 2, _seed, _run}} -> :ok)

    Process.exit(harness, :kill)

    assert await_gone(pids, 200) == []
  end
end
