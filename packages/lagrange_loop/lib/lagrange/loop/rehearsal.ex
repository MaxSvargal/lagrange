defmodule Lagrange.Loop.Rehearsal do
  @moduledoc """
  One real attended coder turn on a scratch repository, recorded as
  `openspec/changes/CHANGE/rehearsal.txt` for the `loop.rehearsal` gate step
  (`coding-loop/FR-246`). The turn never reads the change it is recorded
  for, so one turn serves every change on one lib tree (`coding-loop/FR-351`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Config, Git, Preflight, Repo, Runner, Status, Worktree}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @lib "packages/lagrange_loop/lib"
  @families ~w(haiku sonnet opus)
  @sandbox {__MODULE__, :sandbox}
  @marker ".lagrange-rehearsal"
  @scratch_path ~r{/lagrange-rehearsal-\d+/product/?$}

  # A Mix project in which the commands the coder's prompt orders run (`coding-loop/FR-869`).
  @mix_files %{
    "mix.exs" => """
    defmodule Rehearsal.MixProject do
      use Mix.Project

      def project do
        [
          app: :rehearsal,
          version: "0.0.0",
          aliases: ["gatehouse.affected": &affected/1]
        ]
      end

      defp affected(_args), do: Mix.shell().info("the rehearsal project has no tests to select")
    end
    """,
    ".formatter.exs" => """
    [inputs: ["{lib,test}/**/*.{ex,exs}"]]
    """,
    ".gitignore" => """
    /_build/
    /deps/
    """
  }

  @doc """
  Rehearses `change` of the checkout at `root`, or each change of a list
  through one turn: `{:ok, :converged, path}` (a list of paths for a list),
  or `{:error, text}`. A list's text names every change, and no record is
  written unless the turn converged (`coding-loop/FR-351`). Options:
  `:model` (default the cheapest of the loop's model table), `:executable`
  (the agent CLI, default `claude`, found as `Lagrange.Loop.Agent.Cli.locate/2`
  finds it under `:home`, default the user's home, `coding-loop/FR-420`),
  `:scratch` (the scratch directory),
  `:agent`, `:agent_opts` (whose `:executable` wins), `:profile`,
  `:progress`, `:migrations` (the loop's migrations directory, default
  this checkout's, whose pending migrations `migrate/1` applies inside the
  sandbox) and `:lock_timeout_ms` (how long each of their statements waits
  for a lock, default `Lagrange.Loop.Rehearsal.Migrations.run/2`'s). It writes into the newest archived directory of a change when
  the open one is gone.
  """
  @spec run(Path.t(), String.t() | [String.t(), ...], keyword()) ::
          {:ok, :converged, Path.t() | [Path.t()]} | {:error, String.t()}
  def run(root, change, opts \\ [])

  def run(root, change, opts) when is_binary(change) do
    with {:ok, :converged, [path]} <- turn(root, [change], opts),
         do: {:ok, :converged, path}
  end

  def run(root, [_ | _] = changes, opts) do
    case turn(root, Enum.uniq(changes), opts) do
      {:error, text} ->
        {:error, "no rehearsal recorded for #{Enum.join(changes, ", ")}: " <> text}

      ok ->
        ok
    end
  end

  @doc """
  The open changes of `root` whose `rehearsal.txt` records another tree of
  `#{@lib}` than the working tree's, sorted (`coding-loop/FR-351`).
  """
  @spec stale(Path.t()) :: [String.t()]
  def stale(root) do
    case tree(root) do
      {:ok, tree} ->
        root
        |> Path.join("openspec/changes/*/rehearsal.txt")
        |> Path.wildcard()
        |> Enum.reject(&("tree: #{tree}" in String.split(File.read!(&1), "\n")))
        |> Enum.map(&(&1 |> Path.dirname() |> Path.basename()))
        |> Enum.reject(&(&1 == "archive"))
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  @doc """
  The changes `mix lagrange.loop rehearse --stale` rehearses in `root`: what
  `selector`, a `{module, function}` of arity 1 the product configures as
  `config :lagrange_loop, rehearsal_pending:` (`Config.rehearsal_pending/0`),
  returns for `root`, sorted, so
  the host prepush derive phase rehearses exactly the set its
  `loop.rehearsal` step rejects, missing records included
  (`coding-loop/FR-389`); `stale/1` when the product configures none.
  """
  @spec pending(Path.t(), {module(), atom()} | nil) :: [String.t()]
  def pending(root, nil), do: stale(root)

  def pending(root, {module, function}) do
    unless Code.ensure_loaded?(module) and function_exported?(module, function, 1),
      do:
        raise(
          ArgumentError,
          "config :lagrange_loop, rehearsal_pending: #{inspect({module, function})} " <>
            "names no function of arity 1 here"
        )

    module |> apply(function, [root]) |> Enum.uniq() |> Enum.sort()
  end

  defp turn(root, changes, opts) do
    model = opts[:model] || cheapest(Config.load(root))
    agent_opts = Keyword.get(opts, :agent_opts, [])
    executable = agent_opts[:executable] || Keyword.get(opts, :executable, "claude")
    home = Keyword.get_lazy(opts, :home, &System.user_home/0)
    agent_opts = agent_opts |> Keyword.put(:executable, executable) |> Keyword.put(:home, home)

    scratch =
      opts[:scratch] ||
        Path.join(System.tmp_dir!(), "lagrange-rehearsal-#{System.unique_integer([:positive])}")

    migrations = opts[:migrations] || migrations()
    agent = Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli)

    with {:ok, dirs} <- dirs(root, changes),
         {:ok, tree} <- tree(root),
         {:ok, version} <- version(executable, home),
         :ok <- preflight(changes, agent, agent_opts, migrations) do
      try do
        product = scratch!(scratch, model)

        # The scratch loop's rows live only inside the sandbox and are rolled back with it, so
        # the host's loop database never holds a rehearsal run (`coding-loop/FR-378`). So do the
        # checkout's pending migrations: a lane that adds one rehearses on its own schema.
        sandbox(fn ->
          with :ok <- migrate(migrations, Keyword.take(opts, [:lock_timeout_ms])) do
            result = Runner.run(product, ["rehearsal"], runner_opts(opts, agent_opts, scratch))

            report(dirs, result, product, version, model, tree)
          end
        end)
      rescue
        error -> {:error, "the rehearsal failed inside its sandbox: " <> Exception.message(error)}
      after
        File.rm_rf(scratch)
      end
    end
  end

  defp runner_opts(opts, agent_opts, scratch) do
    [
      agent_opts: agent_opts,
      check: &check/4,
      prepare: false,
      preflight: false,
      land: false,
      worktrees: Path.join(scratch, "worktrees")
    ] ++ Keyword.take(opts, [:agent, :profile, :progress])
  end

  # Before any scratch repository or coder turn (`coding-loop/FR-474`).
  defp preflight(changes, agent, agent_opts, migrations) do
    case Preflight.rehearsal(agent, agent_opts, migrations) do
      [] ->
        :ok

      reasons ->
        {:error,
         "the rehearsal cannot start on this machine: " <>
           Enum.join(reasons, "; ") <>
           ". Rehearse on the loop host instead: mix lagrange.loop rehearse " <>
           Enum.join(changes, " ") <> " --on HOST"}
    end
  end

  defp dirs(root, changes) do
    dirs = Enum.map(changes, &dir(root, &1))

    case for({change, dir} <- Enum.zip(changes, dirs), not File.dir?(dir), do: change) do
      [] -> {:ok, dirs}
      missing -> {:error, "no change directory for #{Enum.join(missing, ", ")}"}
    end
  end

  @doc """
  Runs `fun` in the rehearsal sandbox: one transaction of the loop's
  database that is rolled back when `fun` returns or raises, so nothing it
  writes reaches the database (`coding-loop/FR-378`). Returns `fun`'s value.
  """
  @spec sandbox((-> value)) :: value when value: term()
  def sandbox(fun) do
    # The rollback must reach a transaction the sandbox opened itself.
    if Repo.in_transaction?(),
      do: raise(ArgumentError, "the rehearsal sandbox opens its own transaction")

    key = {@sandbox, make_ref()}
    previous = Process.put(@sandbox, true)

    try do
      # `Ash.transact/3` drops the notifications queued in a transaction it rolls back.
      rolled_back =
        Ash.transact(
          Loop,
          fn ->
            Process.put(key, {:value, fun.()})
            Ash.DataLayer.rollback(Loop, :rehearsal_sandbox)
          end,
          timeout: :infinity,
          return_notifications?: true
        )

      case Process.delete(key) do
        {:value, value} -> value
        nil -> raise rolled_back_error(rolled_back)
      end
    after
      Process.delete(key)
      if previous, do: Process.put(@sandbox, previous), else: Process.delete(@sandbox)
    end
  end

  # `fun` never reached its value: it raised, or something inside it rolled the transaction back,
  # and `Ash.transact/3` returned that as an error. The caller gets the real reason.
  defp rolled_back_error({:error, error}) when is_exception(error), do: error

  defp rolled_back_error({:error, reason}),
    do: "the rehearsal sandbox rolled back: #{inspect(reason)}"

  defp rolled_back_error(other), do: "the rehearsal sandbox ended with #{inspect(other)}"

  @doc "Whether the calling process writes inside the rehearsal sandbox (`coding-loop/FR-378`)."
  @spec sandboxed?() :: boolean()
  def sandboxed?, do: Process.get(@sandbox) == true and Repo.in_transaction?()

  @doc "The loop's migrations directory of the running checkout."
  @spec migrations() :: Path.t()
  def migrations, do: Application.app_dir(:lagrange_loop, "priv/repo/migrations")

  @doc """
  Applies, in version order, the migrations of `dir` the loop's database has
  not run, inside the open rehearsal sandbox, so they roll back with it and
  the database never keeps them (`coding-loop/FR-378`): a lane that adds a
  loop migration rehearses on the schema it brings. Takes no migration lock
  and records no version. `:ok`, or `{:error, text}` naming the migration
  that cannot run in a transaction, that failed, or that waited longer than
  the lock timeout for a table the live loop holds (`:lock_timeout_ms`,
  `Lagrange.Loop.Rehearsal.Migrations.run/2`). Raises outside the sandbox.
  """
  @spec migrate(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def migrate(dir, opts \\ []) do
    unless sandboxed?(),
      do: raise(ArgumentError, "the loop's migrations of a rehearsal run only inside its sandbox")

    __MODULE__.Migrations.run(dir, opts)
  end

  @doc """
  Whether `root` is the scratch repository of a rehearsal: it holds the
  rehearsal marker, or its path is that of a default scratch directory
  (`coding-loop/FR-378`).
  """
  @spec scratch?(Path.t() | nil) :: boolean()
  def scratch?(nil), do: false
  def scratch?(root), do: scratch_path?(root) or File.exists?(Path.join(root, @marker))

  @doc "Whether `root` has the path of a default rehearsal scratch repository."
  @spec scratch_path?(Path.t()) :: boolean()
  def scratch_path?(root), do: Regex.match?(@scratch_path, root)

  @doc """
  The rows a rehearsal left in the loop's database before
  `coding-loop/FR-378`: `{resource, record}` of every loop, task run, event
  and inbox item whose repository root is a default scratch path that is
  gone (`coding-loop/FR-379`). A scratch directory that still exists is kept.
  """
  @spec leftovers() :: [{module(), struct()}]
  def leftovers do
    for resource <- [Event, Item, TaskRun, Loop],
        row <-
          resource |> Ash.Query.filter(contains(repo_root, "lagrange-rehearsal-")) |> Ash.read!(),
        scratch_path?(row.repo_root),
        not File.exists?(row.repo_root),
        do: {resource, row}
  end

  @doc "Destroys `leftovers/0`'s rows; returns them (`coding-loop/FR-379`)."
  @spec purge() :: [{module(), struct()}]
  def purge do
    rows = leftovers()
    Enum.each(rows, fn {_resource, row} -> Ash.destroy!(row) end)
    rows
  end

  @doc """
  Whether `finding` is the `loop.rehearsal` gate step asking for a
  rehearsal of `change` and of no other change (`coding-loop/FR-252`).
  """
  @spec wanted?(map(), String.t()) :: boolean()
  def wanted?(%{step: "loop.rehearsal", message: message}, change) do
    names = Regex.scan(~r/mix lagrange\.loop rehearse (\S+)/, message, capture: :all_but_first)
    names != [] and Enum.all?(names, &(&1 == [change]))
  end

  def wanted?(_finding, _change), do: false

  @doc """
  Whether the `rehearsal.txt` of `change` in `root` records outcome
  `converged` for the current `#{@lib}` tree (`coding-loop/FR-288`).
  """
  @spec current?(Path.t(), String.t()) :: boolean()
  def current?(root, change) do
    with {:ok, tree} <- tree(root),
         {:ok, text} <- File.read(Path.join(dir(root, change), "rehearsal.txt")) do
      lines = String.split(text, "\n")
      "tree: #{tree}" in lines and "outcome: converged" in lines
    else
      _ -> false
    end
  end

  @doc "The files a rehearsal of `change` writes in `root`, relative to it (`coding-loop/FR-298`)."
  @spec written(Path.t(), String.t()) :: [String.t()]
  def written(root, change),
    do: [Path.relative_to(Path.join(dir(root, change), "rehearsal.txt"), root)]

  # A status report that cannot be read must not hide how the rehearsal ended.
  defp report(dirs, result, product, version, model, tree) do
    record(dirs, result, product, version, model, tree)
  rescue
    error ->
      outcome = if match?({:ok, _, _}, result), do: elem(result, 1), else: "refused"

      {:error,
       "the rehearsal ended #{outcome}; its status report failed: " <>
         Exception.message(error)}
  end

  # All or none: records are written only once the turn has converged.
  defp record(dirs, {:ok, :converged, _loop}, product, version, model, tree) do
    text = """
    cli: #{version}
    model: #{model}
    tree: #{tree}
    outcome: converged
    status:
    #{indent(Status.report(product))}
    """

    paths = Enum.map(dirs, &Path.join(&1, "rehearsal.txt"))
    Enum.each(paths, &File.write!(&1, text))
    {:ok, :converged, paths}
  end

  defp record(_dirs, {:ok, outcome, _loop}, product, _version, _model, _tree),
    do: {:error, "the rehearsal ended #{outcome}:\n#{indent(Status.report(product))}"}

  defp record(_dirs, {:refused, reasons}, _product, _version, _model, _tree),
    do: {:error, "the rehearsal refused to start: " <> Enum.join(reasons, "; ")}

  defp dir(root, change) do
    open = Path.join([root, "openspec", "changes", change])

    archived =
      Path.wildcard(Path.join([root, "openspec", "changes", "archive", "????-??-??-" <> change]))

    if File.dir?(open) or archived == [], do: open, else: Enum.max(archived)
  end

  defp indent(text),
    do: text |> String.split("\n", trim: true) |> Enum.map_join("\n", &("  " <> &1))

  defp cheapest(config) do
    names =
      for {_role, by_radius} <- config[:models], {_radius, entry} <- by_radius, do: entry[:model]

    Enum.min_by(names, fn name ->
      Enum.find_index(@families, &String.contains?(name, &1)) || length(@families)
    end)
  end

  defp tree(root) do
    with tree when is_binary(tree) <- Gatehouse.Gates.tree_hash(root),
         {:ok, sub} <- Git.run(root, ["rev-parse", "#{tree}:#{@lib}"]) do
      {:ok, sub}
    else
      _ -> {:error, "#{root} holds no #{@lib}: rehearse runs in the Lagrange checkout"}
    end
  end

  defp version(executable, home) do
    case Lagrange.Loop.Agent.Cli.locate(executable, home) do
      nil ->
        {:error,
         "the agent CLI #{executable} is not on PATH nor in " <>
           Path.join([home || "~", ".local", "bin"])}

      path ->
        case System.cmd(path, ["--version"], stderr_to_stdout: true) do
          {out, 0} -> {:ok, out |> String.split() |> hd()}
          _ -> {:error, "the agent CLI #{path} gives no version"}
        end
    end
  end

  defp check(dir, _gate, _base, _opts),
    do: %{
      passed: true,
      gaming: false,
      findings: [],
      failing: [],
      environment: nil,
      tree: Worktree.snapshot_tree(dir)
    }

  defp scratch!(scratch, model) do
    product = Path.join(scratch, "product")
    change = Path.join([product, "openspec", "changes", "rehearsal"])
    File.mkdir_p!(change)

    other = if model == "sonnet", do: "opus", else: "sonnet"

    File.write!(Path.join(product, ".gatehouse.exs"), """
    [
      extensions: [Lagrange.Loop.Config],
      loop: [models: [coder: #{inspect(model)}, fallback: #{inspect(other)}, reviewer: #{inspect(other)}]]
    ]
    """)

    File.write!(Path.join(product, @marker), "a rehearsal scratch repository\n")
    for {path, text} <- @mix_files, do: File.write!(Path.join(product, path), text)
    File.write!(Path.join(change, "proposal.md"), "# rehearsal\n")

    File.write!(
      Path.join(change, ".openspec.yaml"),
      "schema: lagrange\nblast_radius: contained\n"
    )

    File.write!(
      Path.join(change, "tasks.md"),
      "## 1. Work\n\n- [ ] 1.1 Write lib/a.ex holding `defmodule A do end`\n"
    )

    Git.run!(product, ["init", "-q", "-b", "main"])

    for {key, value} <- [
          {"user.name", "Loop"},
          {"user.email", "loop@example.com"},
          {"commit.gpgsign", "false"}
        ],
        do: Git.run!(product, ["config", key, value])

    Git.run!(product, ["add", "-A"])
    Git.run!(product, ["commit", "-q", "-m", "rehearsal"])
    product
  end
end
