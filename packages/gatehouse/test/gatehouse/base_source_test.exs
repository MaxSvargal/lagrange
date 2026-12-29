defmodule Gatehouse.BaseSourceTest do
  @moduledoc "A diff gate names the base it used and where it came from (`testing/FR-1215`)."
  # guards: Gatehouse.Gates
  use ExUnit.Case, async: true

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    File.write!(Path.join(repo, ".gatehouse.exs"), ~s([base: "main"]\n))
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    File.write!(Path.join(repo, "a.txt"), "b\n")
    {_, 0} = git.(~w(add -A))
    {tree, 0} = git.(~w(write-tree))
    %{tree: String.trim(tree)}
  end

  # Runs a green precommit in a child process, so the environment the gate
  # reads is the one given here and no other.
  defp precommit(repo, env) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(repo)})

    defmodule Steps do
      def steps(:precommit), do: [%Gatehouse.Step{name: "check", run: fn _ -> :ok end, fix: {:edit, "x"}}]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    System.cmd("elixir", paths ++ ["-e", script], cd: repo, env: env, stderr_to_stdout: true)
  end

  @tag scenario: "testing/FR-1215/S1"
  test "the output and the verdict name the base and its source", %{tmp_dir: repo, tree: tree} do
    assert {output, 0} = precommit(repo, [{"GATEHOUSE_BASE", ""}])

    assert output =~ "base: main (from .gatehouse.exs)"
    assert length(String.split(output, "base: main (from")) == 2
    refute output =~ "differs from"

    assert %{"base" => "main", "base_source" => ".gatehouse.exs"} =
             Verdicts.fetch(repo, tree, "precommit")
  end

  @tag scenario: "testing/FR-1215/S2"
  test "a differing GATEHOUSE_BASE warns with both values", %{tmp_dir: repo, tree: tree} do
    assert {output, 0} = precommit(repo, [{"GATEHOUSE_BASE", "develop"}])

    assert output =~ "base: develop (from GATEHOUSE_BASE)"
    assert output =~ ~r/warning:.*GATEHOUSE_BASE=develop.*main/

    # A verdict holds for the variables its run had (`gates/FR-1594`).
    Gatehouse.Config.put_scoped(:base_env, "develop")

    assert %{"base" => "develop", "base_source" => "GATEHOUSE_BASE"} =
             Verdicts.fetch(repo, tree, "precommit")
  end

  test "an override equal to the setting does not warn", %{tmp_dir: repo} do
    assert {output, 0} = precommit(repo, [{"GATEHOUSE_BASE", "main"}])

    assert output =~ "base: main (from GATEHOUSE_BASE)"
    refute output =~ "warning:"
  end
end
