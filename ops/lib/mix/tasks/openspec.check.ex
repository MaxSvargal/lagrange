defmodule Mix.Tasks.Openspec.Check do
  @shortdoc "Runs every OpenSpec and docs process check over one read of openspec/"
  @moduledoc """
  Runs `Ops.Gates.steps(:openspec_check)`, every check even after one fails,
  and exits non-zero when any failed. A tree, check build, fork commit and
  actor it passed return at once; `--all`, or `GATEHOUSE_ALL` under
  `mix check --all`, runs every check regardless (`testing/FR-1172`).
  Otherwise a check that declares `paths:` is passed earlier when its
  content key holds a pass, and records its key when it passes
  (`testing/FR-1290`, `testing/FR-1186`).

      mix openspec.check [--all] [--root DIR]

  `--root DIR` checks the checkout at DIR with this build, as the pre-push
  hook does on a worktree of the remote's main.
  """

  use Mix.Task

  alias Gatehouse.{Gates, Verdicts}

  @gate "openspec.check"
  # Steps side by side: past a few, the checks wait on the disk together and
  # the run is slower than these few (`gates/FR-028`).
  @max_parallel 2

  @impl Mix.Task
  def run(argv) do
    {opts, _args} = OptionParser.parse!(argv, strict: [all: :boolean, root: :string])
    run = fn -> check(Ops.Gates.steps(:openspec_check), Gatehouse.Config.root(), opts) end

    case opts[:root] do
      nil -> run.()
      dir -> File.cd!(dir, run)
    end
  end

  @doc false
  def check(steps, root, opts) do
    # `mix check --all` reaches this task through `GATEHOUSE_ALL`.
    opts = if Gatehouse.ProjectKey.all?(), do: Keyword.put(opts, :all, true), else: opts
    tree = Gates.tree_hash(root)
    ebins = ebins()

    # The rest of the key is read beside the run: `--all` waits for it only
    # at the end (`gates/FR-028`).
    pending =
      Task.async(fn ->
        %{
          tree: tree,
          source: Keyword.get_lazy(opts, :source, fn -> source(ebins) end),
          base: fork(root),
          actor: to_string(Gatehouse.Actor.current())
        }
      end)

    key = if !opts[:all], do: Task.await(pending, :infinity)

    if key && passed?(root, key) do
      Mix.shell().info(
        "#{@gate}: passed on tree #{String.slice(key.tree, 0, 12)}, nothing to rerun"
      )
    else
      results = shared(steps, root, tree, opts)
      key = key || Task.await(pending, :infinity)
      Gatehouse.Catches.record(root, @gate, results)
      outcome = Gates.report(@gate, results)

      if key.tree && Gates.tree_hash(root) == key.tree,
        do: Verdicts.record(root, Map.merge(key, %{gate: @gate, status: "ok"}))

      outcome
    end
  end

  # gates/FR-028: one memo for the run, joined by each step's process, so the
  # inputs several checks read are computed once. testing/FR-1290: without
  # `--all`, a check with `paths:` whose content key holds a pass is passed
  # earlier, and each check with `paths:` that passes records its key.
  defp shared(steps, root, tree, opts) do
    keys = if opts[:all], do: %{}, else: content_keys(steps, root, tree)
    store = if keys != %{}, do: Gatehouse.StepKey.store(root)

    passed = fn step ->
      with key when is_binary(key) <- keys[step.name],
           {:ok, warning} <- Gatehouse.StepKey.recorded(store, key) do
        {:key, key, warning}
      else
        _ -> false
      end
    end

    on_result = fn result ->
      key = keys[result.step.name]

      if is_binary(key) and result.status in [:ok, :warned],
        do: Gatehouse.StepKey.record(store, key, result.message)
    end

    Gatehouse.SourceCache.memoized(fn memo ->
      steps
      |> Enum.map(fn step ->
        %{
          step
          | run: fn argv -> Gatehouse.SourceCache.memoized(memo, fn -> step.run.(argv) end) end
        }
      end)
      |> Gates.run(
        [
          budget_s: Ops.Gates.run_budget_s(:openspec_check),
          gate: @gate,
          max_parallel: @max_parallel,
          passed: passed,
          on_result: on_result
        ] ++ Gatehouse.Warns.option(:openspec_check, root, opts[:today])
      )
    end)
  end

  # The `testing/FR-1186` content key of each check that declares `paths:`;
  # an actor check's key holds the actor.
  defp content_keys(steps, root, tree) do
    keyed = Enum.filter(steps, &(&1.paths not in [nil, []]))
    actor = to_string(Gatehouse.Actor.current())
    inputs = Map.new(keyed, &{&1.name, if(&1.actor, do: "actor " <> actor, else: "")})
    Gatehouse.StepKey.keys(keyed, inputs, root, tree: tree)
  end

  @doc "The check build a verdict names, read by `mix gatehouse.passed openspec.check` (`gates/FR-066`)."
  def build, do: source(ebins())

  @doc "A hash of every `.beam` under `dirs`, the build the checks run from."
  def source(dirs) do
    dirs
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.beam")))
    |> Enum.sort()
    |> Task.async_stream(&[Path.basename(&1), File.read!(&1)],
      max_concurrency: 16,
      timeout: :infinity
    )
    |> Enum.reduce(:crypto.hash_init(:sha256), fn {:ok, data}, acc ->
      :crypto.hash_update(acc, data)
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
