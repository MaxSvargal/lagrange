defmodule Mix.Tasks.Gatehouse.Openspec.TreeCheck do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a commit's own OpenSpec tree has an id or status finding"
  @moduledoc """
  Runs the whole-tree checks of `mix gatehouse.openspec.ids` and
  `mix gatehouse.openspec.status` (without `--fix`) on the `openspec/`
  tree of a commit, read from the repository's objects, never from the
  working tree (`testing/FR-1403`). Changes no file and writes no pass.

      mix gatehouse.openspec.tree_check SHA
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Ids, Status, Tree}

  @impl Mix.Task
  def run([sha]) do
    root = Gatehouse.Config.root()
    settings = Gatehouse.OpenSpec.settings(root)
    tmp = Path.join(System.tmp_dir!(), "tree_check-#{System.unique_integer([:positive])}")
    File.mkdir_p!(tmp)

    try do
      extract!(root, sha, settings[:root], tmp)
      report(sha, findings(Tree.load(tmp, settings), settings))
    after
      File.rm_rf(tmp)
    end
  end

  def run(_argv), do: Mix.raise("usage: mix gatehouse.openspec.tree_check SHA")

  defp extract!(root, sha, dir, tmp) do
    case git(root, ["cat-file", "-e", "#{sha}^{commit}"]) do
      {_, 0} -> :ok
      {out, _} -> Mix.raise("tree_check: #{sha} is no commit here: #{String.trim(out)}")
    end

    with {_, 0} <- git(root, ["cat-file", "-e", "#{sha}:#{dir}"]) do
      tar = Path.join(tmp, "openspec.tar")

      case git(root, ["archive", "--format=tar", "-o", tar, sha, "--", dir]) do
        {_, 0} -> :ok
        {out, _} -> Mix.raise("tree_check: git archive #{sha} failed: #{String.trim(out)}")
      end

      case System.cmd("tar", ["-xf", tar, "-C", tmp], stderr_to_stdout: true) do
        {_, 0} -> File.rm!(tar)
        {out, _} -> Mix.raise("tree_check: tar of #{sha} failed: #{String.trim(out)}")
      end
    end
  end

  defp git(root, args), do: System.cmd("git", ["-C", root | args], stderr_to_stdout: true)

  defp findings(tree, settings) do
    Enum.map(Ids.collisions(tree), &("  " <> Ids.describe(&1))) ++
      Enum.map(Status.offenders(tree, settings), &"  #{&1.file}  #{Status.reason(&1, settings)}") ++
      Enum.map(Status.marker_findings(tree), &"  #{&1.file}  #{&1.message}")
  end

  defp report(sha, []), do: Mix.shell().info("tree_check: #{sha}: no id or status finding")

  defp report(sha, lines) do
    Mix.raise("tree_check: #{length(lines)} findings on #{sha}:\n" <> Enum.join(lines, "\n"))
  end
end
