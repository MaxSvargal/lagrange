defmodule Mix.Tasks.Lagrange.Migrations.Check do
  use Boundary, classify_to: Lagrange.Platform.MigrationClassifier
  @shortdoc "Fails on a migration the serving release would not survive"

  @moduledoc """
  Classifies each migration added since a base with
  `Lagrange.Platform.MigrationClassifier` (`deployment/FR-235`,
  `deployment/FR-072`). A drop, a rename, a type change or an operation it
  cannot read fails unless the migration declares `@contraction true`; so
  does an index created without `concurrently: true` on a table the
  migration did not create, a composite foreign key that comes before the
  unique key it points at, and an index two of the migrations create. A
  contraction that raises on the data it finds
  names its move, `@moves [Module]` (`deployment/FR-090`). Those two markers
  are read from the source, never by the module, so a migration that sets one
  registers it with `Module.register_attribute(__MODULE__, :contraction, persist: true)`
  (or `:moves`); a fresh test database compiles the migration, and
  `--warnings-as-errors` fails the suite on a marker nothing reads.

      mix lagrange.migrations.check
      mix lagrange.migrations.check --base origin/main --paths 'packages/*/priv/repo/migrations'
      mix lagrange.migrations.check priv/repo/migrations/20261025000000_x.exs

  `--base` defaults to where `HEAD` left the base of the precommit,
  `Gatehouse.Base` (`testing/FR-1556`), or the local `main` where gatehouse is
  not loaded; the run prints which. `--paths`, which
  may repeat and may hold a glob, names the migration directories; by
  default they are `priv/repo/migrations` of each app of the Mix project.
  Paths given as arguments are checked whether or not they are new.
  """
  @moduledoc tier: :public

  use Mix.Task

  alias Lagrange.Platform.{MigrationClassifier, MigrationOrder}

  @switches [base: :string, paths: :keep]
  @migration ~r/\A\d+_[^\/]+\.exs\z/
  @contraction ~r/^\s*@contraction\s+true\b/m

  @impl Mix.Task
  def run(argv) do
    {opts, files} = OptionParser.parse!(argv, strict: @switches)

    paths =
      if files == [],
        do: added(opts[:base] || base(), dirs(Keyword.get_values(opts, :paths))),
        else: files

    sources = for path <- paths, {:ok, source} <- [File.read(path)], do: {path, source}

    findings =
      for {path, source} <- sources,
          finding <- unregistered(source) ++ findings(source),
          do: {path, finding}

    order = sources |> Enum.sort_by(&Path.basename(elem(&1, 0))) |> MigrationOrder.faults()
    failures = for {path, finding} <- findings ++ order, do: "  #{path}: #{finding}"

    if failures != [] do
      Mix.raise("""
      lagrange.migrations.check: the serving release would not survive these migrations
      #{Enum.join(failures, "\n")}
      Ship a removal or rename as expand then contract; mark the contracting
      migration `@contraction true` once no serving release reads what it removes.
      """)
    end

    Mix.shell().info("lagrange.migrations.check: #{length(paths)} migration(s) checked")
  end

  # What in a migration's source the serving release would not survive, one line each.
  @doc false
  @spec findings(String.t()) :: [String.t()]
  def findings(source) do
    if Regex.match?(@contraction, source), do: unnamed_move(source), else: unmarked(source)
  end

  # A marker the classifier reads from the source is set, never read, and not registered.
  @doc false
  @spec unregistered(String.t()) :: [String.t()]
  def unregistered(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        nodes = ast |> Macro.prewalker() |> Enum.to_list()

        for name <- [:contraction, :moves],
            Enum.any?(nodes, &marker_set?(&1, name)),
            not Enum.any?(nodes, &marker_read?(&1, name)),
            not Enum.any?(nodes, &marker_registered?(&1, name)),
            do:
              "@#{name} is set and never read: add " <>
                "`Module.register_attribute(__MODULE__, :#{name}, persist: true)` before it"

      {:error, _unreadable} ->
        []
    end
  end

  defp marker_set?({:@, _, [{name, _, [_value]}]}, name), do: true
  defp marker_set?(_node, _name), do: false

  defp marker_read?({:@, _, [{name, _, context}]}, name) when context in [nil, []], do: true
  defp marker_read?(_node, _name), do: false

  defp marker_registered?(
         {{:., _, [{:__aliases__, _, [:Module]}, :register_attribute]}, _, [_module, name | _]},
         name
       ),
       do: true

  defp marker_registered?(_node, _name), do: false

  defp dirs([]) do
    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}
    for {_app, path} <- apps, do: Path.join(path, "priv/repo/migrations")
  end

  defp dirs(globs), do: Enum.flat_map(globs, &Path.wildcard/1)

  # ⚠️ gatehouse is a tool of the project that runs the check, no dependency of this package.
  defp base do
    {ref, source} =
      if Code.ensure_loaded?(Gatehouse.Base),
        do: apply(Gatehouse.Base, :resolve, []),
        else: {"main", :default}

    Mix.shell().info("lagrange.migrations.check: base #{ref} (#{source})")

    case System.cmd("git", ["merge-base", ref, "HEAD"], stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _no_base -> "HEAD"
    end
  end

  # Migrations under `dirs` that `base` lacks: added in a commit since it, staged,
  # or untracked. Paths are relative to the current directory.
  defp added(_base, []), do: []

  defp added(base, dirs) do
    {diff, 0} =
      System.cmd(
        "git",
        ["diff", "--relative", "--name-only", "--diff-filter=A", base, "--"] ++ dirs
      )

    {new, 0} = System.cmd("git", ["ls-files", "--others", "--exclude-standard", "--"] ++ dirs)

    for path <- String.split(diff <> "\n" <> new, "\n", trim: true),
        Regex.match?(@migration, Path.basename(path)),
        uniq: true,
        do: path
  end

  defp unnamed_move(source) do
    with {:ok, ast} <- Code.string_to_quoted(source),
         nodes = ast |> Macro.prewalker() |> Enum.to_list(),
         true <- Enum.any?(nodes, &match?({:raise, _, [_ | _]}, &1)),
         false <- Enum.any?(nodes, &names_a_move?/1) do
      ["guarded contraction names no move: add @moves [Module]"]
    else
      _unguarded_or_named -> []
    end
  end

  defp names_a_move?({:@, _, [{:moves, _, [names]}]}) when is_list(names),
    do: Enum.any?(names, &match?({:__aliases__, _, _}, &1))

  defp names_a_move?(_node), do: false

  defp unmarked(source) do
    case MigrationClassifier.analyze(source) do
      {:error, {:unreadable, reason}} ->
        ["unreadable: #{reason}"]

      {:ok, entries} ->
        created = for entry <- entries, table = created_table(entry.node), do: table

        Enum.flat_map(entries, fn
          %{category: :additive} = entry ->
            if blocking_index?(entry, created),
              do: [
                "index without `concurrently: true` on an existing table: `#{entry.statement}`"
              ],
              else: []

          entry ->
            ["#{entry.category}: `#{entry.statement}`"]
        end)
    end
  end

  defp created_table({create, _, [subject | _]})
       when create in [:create, :create_if_not_exists] do
    case unwrap(subject) do
      {:table, _, [table | _]} -> literal(table)
      _other -> nil
    end
  end

  defp created_table(_node), do: nil

  defp blocking_index?(%{node: {:create, _, [subject | _]}, statement: statement}, created) do
    case unwrap(subject) do
      {index, _, [table | _]} when index in [:index, :unique_index] ->
        literal(table) not in created and not (statement =~ ~r/concurrently:\s*true/)

      _other ->
        false
    end
  end

  defp blocking_index?(%{node: {:execute, _, _}, statement: statement}, _created),
    do: statement =~ ~r/CREATE\s+(UNIQUE\s+)?INDEX/i and not (statement =~ ~r/CONCURRENTLY/i)

  defp blocking_index?(_entry, _created), do: false

  defp unwrap({:if_not_exists, _, [subject | _]}), do: subject
  defp unwrap(subject), do: subject

  defp literal({:__block__, _, [value]}), do: to_string(value)
  defp literal(value) when is_atom(value) or is_binary(value), do: to_string(value)
  defp literal(_other), do: nil
end
