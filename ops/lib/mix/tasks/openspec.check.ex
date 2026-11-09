defmodule Mix.Tasks.Openspec.Check do
  @shortdoc "Runs every OpenSpec and docs process check over one read of openspec/"
  @moduledoc """
  Runs `Ops.Gates.steps(:openspec_check)`, every check even after one fails,
  and exits non-zero when any failed. A tree, check build, fork commit and
  actor it passed return at once; `--all` runs every check regardless
  (`testing/FR-1172`).

      mix openspec.check [--all]
  """

  use Mix.Task

  alias Gatehouse.{Gates, Verdicts}

  @gate "openspec.check"

  @impl Mix.Task
  def run(argv) do
    {opts, _args} = OptionParser.parse!(argv, strict: [all: :boolean])
    check(Ops.Gates.steps(:openspec_check), Gatehouse.Config.root(), opts)
  end

  @doc false
  def check(steps, root, opts) do
    key = %{
      tree: Gates.tree_hash(root),
      source: Keyword.get_lazy(opts, :source, fn -> source(ebins()) end),
      base: fork(root),
      actor: to_string(Gatehouse.Actor.current())
    }

    if !opts[:all] && passed?(root, key) do
      Mix.shell().info(
        "#{@gate}: passed on tree #{String.slice(key.tree, 0, 12)}, nothing to rerun"
      )
    else
      results = Gates.run(steps)
      Gatehouse.Catches.record(root, @gate, results)
      outcome = Gates.report(@gate, results)

      if key.tree && Gates.tree_hash(root) == key.tree,
        do: Verdicts.record(root, Map.merge(key, %{gate: @gate, status: "ok"}))

      outcome
    end
  end

  @doc "A hash of every `.beam` under `dirs`, the build the checks run from."
  def source(dirs) do
    dirs
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.beam")))
    |> Enum.sort()
    |> Enum.reduce(:crypto.hash_init(:sha256), fn path, acc ->
      :crypto.hash_update(acc, [path |> Path.basename(), File.read!(path)])
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp passed?(root, key) do
    row = key.tree && Verdicts.fetch(root, key.tree, @gate)

    row != nil and row["status"] == "ok" and
      Enum.all?([:source, :base, :actor], &(row[to_string(&1)] == Map.fetch!(key, &1)))
  end

  # lagrange_ops and every dependency it takes by path inside the repository.
  defp ebins do
    inside = &String.starts_with?(Path.expand(&2), Path.expand(&1) <> "/")

    apps =
      for {app, path} <- Mix.Project.deps_paths(),
          inside.(Gatehouse.Config.root(), path),
          not inside.(Mix.Project.deps_path(), path),
          do: app

    for app <- [:lagrange_ops | apps],
        dir = :code.lib_dir(app),
        is_list(dir),
        do: Path.join(dir, "ebin")
  end

  defp fork(root) do
    case Gatehouse.Base.fork(root, Gatehouse.Base.ref(root)) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end
end
