defmodule Mix.Tasks.Gatehouse.Openspec.TreeCheck do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a commit's own OpenSpec tree has an id or status finding"
  @moduledoc """
  Runs the whole-tree checks of `mix gatehouse.openspec.ids` and
  `mix gatehouse.openspec.status` (without `--fix`) on the `openspec/`
  tree of a commit, read from the repository's objects, never from the
  working tree (`testing/FR-1403`). Changes no file and writes no pass.
  A status finding counts only in what SHA changed since it left the base,
  `--base REF` or `Gatehouse.Base.ref/1`, the newer of its upstream and
  the ref; a ref that holds SHA itself is no base (`verification/FR-10637`);
  `--all` counts every one (`verification/FR-9200`).

      mix gatehouse.openspec.tree_check SHA [--base REF | --all]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Ids, Scope, Status, Tasks, Tree}

  @impl Mix.Task
  def run([sha | argv]) do
    {opts, []} = OptionParser.parse!(argv, strict: [base: :string, all: :boolean])
    root = Gatehouse.Config.root()
    settings = Gatehouse.OpenSpec.settings(root)

    Gatehouse.TempPath.with_path("tree_check", fn tmp ->
      File.mkdir_p!(tmp)
      touched = if !opts[:all], do: touched(root, opts[:base] || Gatehouse.Base.ref(root), sha)

      extract!(root, sha, settings[:root], tmp)
      tree = Tree.load(tmp, settings)
      touch_deferral_files!(root, sha, tree, tmp)
      report(sha, findings(tree, settings, touched))
    end)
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

  # A `{later:}` marker may name a file outside `openspec/`, which the extract lacks.
  defp touch_deferral_files!(root, sha, tree, tmp) do
    for change <- tree.changes,
        %{markers: %{"later" => later}} <- Tasks.parse(change.tasks),
        word = later |> String.split() |> List.first("") |> String.trim("`"),
        word != "" and Path.type(word) == :relative and ".." not in Path.split(word),
        {"blob" <> _, 0} <- [git(root, ["cat-file", "-t", "#{sha}:#{word}"])] do
      path = Path.join(tmp, word)
      File.mkdir_p!(Path.dirname(path))
      File.touch!(path)
    end
  end

  defp git(root, args), do: System.cmd("git", ["-C", root | args], stderr_to_stdout: true)

  defp touched(root, ref, sha) do
    with base when base != nil <- fork(root, ref, sha),
         files when files != nil <-
           ok(git(root, ["diff", "--name-only", "--no-renames", base, sha])) do
      String.split(files, "\n", trim: true)
    end
  end

  defp fork(root, ref, sha) do
    head = ok(git(root, ["rev-parse", sha <> "^{commit}"]))
    up = ok(git(root, ["merge-base", ref <> "@{upstream}", sha]))
    local = ok(git(root, ["merge-base", ref, sha]))

    cond do
      local in [nil, head] -> up
      up == nil or match?({_, 0}, git(root, ["merge-base", "--is-ancestor", up, local])) -> local
      true -> up
    end
  end

  defp ok({out, 0}), do: String.trim(out)
  defp ok(_failed), do: nil

  defp findings(tree, settings, touched) do
    scoped? = &(touched == nil or Scope.touched?(&1.file, touched, settings))

    Enum.map(Ids.collisions(tree), &("  " <> Ids.describe(&1))) ++
      for(
        row <- Status.offenders(tree, settings),
        scoped?.(row),
        do: "  #{row.file}  #{Status.reason(row, settings)}"
      ) ++
      for(
        finding <- Status.marker_findings(tree),
        scoped?.(finding),
        do: "  #{finding.file}  #{finding.message}"
      )
  end

  defp report(sha, []), do: Mix.shell().info("tree_check: #{sha}: no id or status finding")

  defp report(sha, lines) do
    Mix.raise("tree_check: #{length(lines)} findings on #{sha}:\n" <> Enum.join(lines, "\n"))
  end
end
