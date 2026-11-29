defmodule Gatehouse.GatesTreePassTest do
  @moduledoc "A green precommit records a verdict on the tree it checked (`testing/FR-1113`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    File.write!(Path.join(repo, "a.txt"), "b\n")
    {_, 0} = git.(~w(add -A))
    {tree, 0} = git.(~w(write-tree))
    %{tree: String.trim(tree)}
  end

  defp precommit(repo, step, opts \\ "[]") do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(repo)})

    defmodule Steps do
      def steps(:precommit), do: [%Gatehouse.Step{name: "check", run: fn _ -> #{step} end, fix: {:edit, "x"}}]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], #{opts})
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    # A load the test sets (`testing/FR-1348`): 0.5 under any ceiling, so a
    # red is never an overload red that waits for a calmer seat.
    loadavg = Path.join(repo, "_build/loadavg")
    File.mkdir_p!(Path.dirname(loadavg))
    File.write!(loadavg, "0.5 0.5 0.5\n")

    env = [
      {"GATEHOUSE_LOADAVG", loadavg},
      {"GATEHOUSE_SEAT_CPUS", "14"},
      {"GATEHOUSE_LOAD_PER_CPU", nil}
    ]

    System.cmd("elixir", paths ++ ["-e", script], cd: repo, env: env, stderr_to_stdout: true)
  end

  @tag subject: "Gatehouse.Gates/records-a-green-precommit"
  test "a green precommit records the tree it checked", %{
    tmp_dir: repo,
    tree: tree
  } do
    assert {_, 0} = precommit(repo, ":ok")

    assert %{"status" => "ok", "gate" => "precommit"} = Verdicts.fetch(repo, tree, "precommit")
  end

  @tag scenario: "testing/FR-1113/S4"
  test "testing/FR-1113/S4 a failed precommit records nothing", %{tmp_dir: repo, tree: tree} do
    assert {output, status} = precommit(repo, ~s[Mix.raise("broken")])

    assert status != 0
    assert output =~ "check"
    assert Verdicts.fetch(repo, tree, "precommit") == nil
    assert Verdicts.all(repo) == []
  end

  @tag scenario: "testing/FR-1113/S4"
  test "testing/FR-1113/S4 a run that changes the tree records nothing", %{tmp_dir: repo} do
    step = ~s[File.write!(Path.join(#{inspect(repo)}, "made.txt"), "x"); :ok]

    assert {_, 0} = precommit(repo, step)
    assert Verdicts.all(repo) == []
  end

  defp marker(repo) do
    File.mkdir_p!(Path.join(repo, "_build"))
    Path.join(repo, "_build/marker")
  end

  defp runs(marker), do: marker |> File.read() |> elem(1) |> String.split("\n", trim: true)

  defp counting(marker), do: ~s|File.write!(#{inspect(marker)}, "run\n", [:append]); :ok|

  @tag scenario: "testing/FR-1113/S5"
  test "testing/FR-1113/S5 a precommit of a tree that passed runs no step", %{tmp_dir: repo} do
    marker = marker(repo)

    assert {_, 0} = precommit(repo, counting(marker))
    assert runs(marker) == ["run"]

    assert {output, 0} = precommit(repo, counting(marker))
    assert output =~ "precommit: passed on tree"
    assert output =~ "nothing to rerun"
    assert runs(marker) == ["run"]

    assert {_, 0} = precommit(repo, counting(marker), "[all: true]")
    assert runs(marker) == ["run", "run"]
  end

  @tag scenario: "testing/FR-1113/S5"
  test "testing/FR-1113/S5 a red verdict on the tree runs the steps", %{tmp_dir: repo, tree: tree} do
    marker = marker(repo)
    :ok = Verdicts.record(repo, %{tree: tree, gate: "precommit", status: "failed"})

    assert {_, 0} = precommit(repo, counting(marker))
    assert runs(marker) == ["run"]
  end
end
