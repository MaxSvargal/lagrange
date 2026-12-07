defmodule Gatehouse.Tests.FlakeLedgerTest do
  @moduledoc "`testing/FR-915`: every pass on retry is recorded in a ledger every worktree shares."
  # protects: a test that passed on retry leaves a row, and the lane's result is unchanged
  use ExUnit.Case, async: true

  alias Gatehouse.Catches
  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    git = fn args, dir -> {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true) end
    git.(["init", "-b", "main", "-q"], root)
    %{root: root, git: git, reruns: Lanes.alone_reruns(nil)}
  end

  defp app(root, name, body, settle \\ "") do
    File.mkdir_p!(Path.join(root, "#{name}/test"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "#{name}/test/#{name}_test.exs"), """
    defmodule #{Macro.camelize(name)}.CountedTest do
      use ExUnit.Case, async: true

      defp run_number(key) do
        counter = Path.expand("../tmp/runs-\#{key}.count", __DIR__)
        File.mkdir_p!(Path.dirname(counter))
        File.write!(counter, "run\\n", [:append])
        counter |> File.read!() |> String.split("\\n", trim: true) |> length()
      end

    #{body}
    #{settle}
    end
    """)

    File.write!(Path.join(root, "#{name}/test/#{name}_worker.ex"), """
    defmodule #{Macro.camelize(name)}.Worker do
    end
    """)

    [{name, name, [], [{"MIX_ENV", "test"}]}]
  end

  defp commit(root, git) do
    git.(["add", "-A"], root)

    git.(
      ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "fixture"],
      root
    )
  end

  defp rows(root) do
    root
    |> Catches.path("flakes.tsv")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split(&1, "\t"))
  end

  @tag subject: "testing/FR-915/S1"
  test "testing/FR-915/S1 a retry pass is recorded", %{root: root, git: git, reruns: reruns} do
    lanes =
      app(root, "load", """
        test "fails on its first run only" do
          refute run_number("a") == 1
        end
      """)

    commit(root, git)

    assert {:warned, _} = Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)

    assert [[at, "test", "Load.CountedTest", name, file, blob, "load", seed, "main", head, "1"]] =
             rows(root)

    assert at =~ ~r/^\d{4}-\d\d-\d\dT/
    assert name == "test fails on its first run only"
    assert file == "load/test/load_test.exs"

    assert {expected, 0} =
             System.cmd("git", ["rev-parse", "HEAD:load/test/load_test.exs"], cd: root)

    assert blob == String.trim(expected)
    assert seed =~ ~r/^\d+$/
    assert head =~ ~r/^[0-9a-f]{7,}$/
  end

  @tag subject: "testing/FR-915/S2"
  test "testing/FR-915/S2 a partial retry records the tests that passed", %{
    root: root,
    git: git,
    reruns: reruns
  } do
    lanes =
      app(root, "part", """
        test "fails on its first run only" do
          refute run_number("a") == 1
        end

        test "fails on its first and second run" do
          refute run_number("b") in [1, 2]
        end
      """)

    commit(root, git)

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)
      end

    assert error.message =~ "fails alone"

    assert [[_, "test", "Part.CountedTest", "test fails on its first run only", _ | _] = row] =
             rows(root)

    assert List.last(row) == "1"
  end

  @tag subject: "testing/FR-915/S3"
  test "testing/FR-915/S3 two worktrees share the ledger", %{root: root, git: git} do
    git.(
      ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "i"],
      root
    )

    other = root <> "-wt"
    git.(["worktree", "add", "-q", "-b", "other", other], root)

    on_exit(fn -> File.rm_rf(other) end)

    Gatehouse.Tests.FlakeLedger.record_unattributed(
      root,
      "one",
      "unattributed job: q Some.Worker 1\n",
      root
    )

    Gatehouse.Tests.FlakeLedger.record_unattributed(
      other,
      "two",
      "unattributed job: q Other.Worker 2\n",
      other
    )

    assert [[_, "unattributed", "Some.Worker" | _], [_, "unattributed", "Other.Worker" | _]] =
             rows(root)
  end

  @tag subject: "testing/FR-915/S4"
  test "testing/FR-915/S4 an unattributed job is recorded against its worker", %{
    root: root,
    git: git,
    reruns: reruns
  } do
    lanes =
      app(
        root,
        "orphan",
        """
          test "settles" do
            IO.puts("unattributed job: default Orphan.Worker 7")
            IO.puts("unattributed job: default Orphan.Worker 8")
          end
        """
      )

    File.write!(Path.join(root, "orphan/lib_worker.ex"), "defmodule Orphan.Worker do\nend\n")
    commit(root, git)

    assert :ok = Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)

    assert [
             [
               _,
               "unattributed",
               "Orphan.Worker",
               "-",
               "orphan/lib_worker.ex",
               blob,
               "orphan",
               _,
               "main",
               _,
               "0"
             ]
           ] =
             rows(root)

    assert blob =~ ~r/^[0-9a-f]{40}$/
  end
end
