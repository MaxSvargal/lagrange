defmodule Gatehouse.Store do
  @moduledoc """
  The register of stores (`coding-loop/FR-705`): one row per store an agent
  or a tool writes, contributed by gatehouse, by each module under
  `extensions:` that exports `stores/0`, and by `stores:` of
  `.gatehouse.exs`; gatehouse's own are `priv/stores.tsv`. The check names
  a package module writing a path no row matches, two rows claiming one
  path, a `local` or `telemetry` path git tracks, and a row of class `run`
  or `telemetry`, or `truth` with merge `union`, whose `identity` maps
  fewer than the nine identity fields (`coding-loop/FR-706`). `identity`
  maps each field to the column or key it is written to, as
  `"field=column ..."` or a map. A row naming `duplicate_of:` is listed
  with its readers (`coding-loop/FR-710`), and a `local` row outside
  `$XDG_STATE_HOME/<package>/<repo-key>/` and `_build/<package>/` fails
  unless it is marked `legacy:` (`coding-loop/FR-711`).
  """

  @fields ~w(id path class schema writer readers retention merge)a
  @identity ~w(at repo change task requirement actor session kind source)
  @classes ~w(truth run preference view telemetry local)
  @merges ~w(union rewrite database none)
  @writes [:write, :write!, :touch, :touch!]
  @opens [:open, :open!]
  @store_file ~r/^[\w.\/<>-]*[\w-]\.(tsv|jsonl|json|log|md|txt)$/
  @columns @fields ++ [:identity, :duplicate_of, :legacy]
  @roots [~r{^\$XDG_STATE_HOME/[\w.-]+/<repo-key>/}, ~r{^_build/[\w.-]+/}]
  @root_text "$XDG_STATE_HOME/<package>/<repo-key>/ or _build/<package>/"

  @type row :: %{atom() => String.t()}

  @doc "The six classes."
  @spec classes() :: [String.t()]
  def classes, do: @classes

  @doc false
  @spec identity() :: [String.t()]
  def identity, do: @identity

  @doc "The row fields, in print order."
  @spec fields() :: [atom()]
  def fields, do: @fields

  @doc """
  The register under `root`: gatehouse's rows, then each extension's, then
  `stores:`. `{:error, messages}` when an id is contributed twice.
  """
  @spec rows(Path.t(), keyword()) :: {:ok, [row()]} | {:error, [String.t()]}
  def rows(root, opts \\ []) do
    config = Keyword.get_lazy(opts, :config, fn -> Gatehouse.Config.read(root) end)

    extensions =
      for ext <- Keyword.get(config, :extensions, []),
          Code.ensure_loaded?(ext),
          function_exported?(ext, :stores, 0),
          do: {inspect(ext), ext.stores()}

    own = table(Application.app_dir(:gatehouse, "priv/stores.tsv"))
    register([{"gatehouse", own} | extensions] ++ [{".gatehouse.exs", config[:stores] || []}])
  end

  @doc """
  The rows of a store table at `path`: a header line, then one tab-separated
  row per store in the columns #{Enum.join(@columns, ", ")}; an empty cell
  is left out.
  """
  @spec table(Path.t()) :: [map()]
  def table(path) do
    [_header | lines] = path |> File.read!() |> String.split("\n", trim: true)

    for line <- lines do
      for {k, v} <- Enum.zip(@columns, String.split(line, "\t")), v != "", into: %{}, do: {k, v}
    end
  end

  @doc false
  @spec register([{String.t(), [map() | keyword()]}]) :: {:ok, [row()]} | {:error, [String.t()]}
  def register(contributions) do
    rows =
      for {who, rows} <- contributions, row <- rows do
        {identity, row} = row |> Map.new() |> Map.pop(:identity)
        row = Map.new(row, fn {k, v} -> {k, to_string(v)} end)

        Map.merge(Map.new(@fields, &{&1, ""}), row)
        |> Map.merge(%{contributor: who, identity: mapping(identity)})
      end

    case for {id, [_, _ | _] = same} <- Enum.group_by(rows, & &1.id),
             do: "store #{id} is contributed by #{Enum.map_join(same, " and ", & &1.contributor)}" do
      [] -> {:ok, rows}
      duplicates -> {:error, Enum.sort(duplicates)}
    end
  end

  @doc "The rows as aligned text."
  @spec render([row()]) :: String.t()
  def render(rows) do
    lines = [
      Enum.map(@fields, &to_string/1) | Enum.map(rows, &Enum.map(@fields, fn f -> &1[f] end))
    ]

    widths =
      for i <- 0..(length(@fields) - 1),
          do: lines |> Enum.map(&String.length(Enum.at(&1, i))) |> Enum.max()

    Enum.map_join(lines, "\n", fn cells ->
      cells
      |> Enum.zip(widths)
      |> Enum.map_join("  ", fn {c, w} -> String.pad_trailing(c, w) end)
      |> String.trim_trailing()
    end) <> "\n"
  end

  @doc """
  The failures of `rows` under `root`: a row of an unknown class or merge
  mode, a package module writing a path literal no row matches, two rows
  claiming one path, and a `local` or `telemetry` path git tracks.
  Option `:sources` overrides the globs scanned (default `packages/*/lib/**/*.ex`).
  """
  @spec check(Path.t(), [row()], keyword()) :: [String.t()]
  def check(root, rows, opts \\ []) do
    sources = Keyword.get(opts, :sources, ["packages/*/lib/**/*.ex"])

    Enum.flat_map(rows, &row_failures/1) ++
      unregistered(root, rows, sources) ++
      shared(rows) ++ tracked(root, rows) ++ duplicates(rows) ++ roots(rows)
  end

  @doc """
  What `--check` prints without failing: each `duplicate_of:` row with its
  readers, and each `legacy:` row whose `local` path lies outside the roots.
  """
  @spec warnings([row()]) :: [String.t()]
  def warnings(rows) do
    for(
      %{duplicate_of: of} = row <- rows,
      of not in [nil, ""],
      do: "store #{row.id} (#{row.path}) duplicates #{of}; its readers: #{row.readers}"
    ) ++
      for row <- rows, outside?(row), legacy?(row) do
        "store #{row.id} (#{row.path}) is a legacy-path outside #{@root_text}"
      end
  end

  defp duplicates(rows) do
    ids = MapSet.new(rows, & &1.id)

    for %{duplicate_of: of} = row <- rows,
        of not in [nil, ""],
        of not in ids,
        do: "store #{row.id}: duplicate_of names no store #{of}"
  end

  defp roots(rows) do
    for row <- rows,
        outside?(row),
        not legacy?(row),
        do:
          "store #{row.id}: its local path #{row.path} lies outside #{@root_text}; move it under one"
  end

  defp outside?(%{class: "local", path: path}), do: not Enum.any?(@roots, &Regex.match?(&1, path))
  defp outside?(_row), do: false

  defp legacy?(row), do: row[:legacy] not in [nil, "", "false"]

  defp mapping(nil), do: []

  defp mapping(text) when is_binary(text) do
    for pair <- String.split(text, ~r/\s+/, trim: true) do
      case String.split(pair, "=", parts: 2) do
        [field, column] -> {field, column}
        [field] -> {field, ""}
      end
    end
  end

  defp mapping(map), do: Enum.map(map, fn {k, v} -> {to_string(k), to_string(v)} end)

  defp identity?(%{class: class, merge: merge}),
    do: class in ~w(run telemetry) or (class == "truth" and merge == "union")

  defp row_failures(row) do
    missing = @identity -- Enum.map(row.identity, &elem(&1, 0))

    cond do
      row.class not in @classes ->
        ["store #{row.id}: class #{inspect(row.class)} is none of #{Enum.join(@classes, ", ")}"]

      row.merge not in @merges ->
        ["store #{row.id}: merge #{inspect(row.merge)} is none of #{Enum.join(@merges, ", ")}"]

      identity?(row) and missing != [] ->
        ["store #{row.id}: its schema maps no #{Enum.join(missing, ", ")} of the identity"]

      true ->
        []
    end
  end

  defp unregistered(root, rows, sources) do
    for {file, source} <- sources(root, sources),
        {module, path, line} <- writes(source),
        not Enum.any?(rows, &claims?(&1, path)),
        uniq: true,
        do: "#{module} (#{file}:#{line}) writes #{path}; no store row matches it"
  end

  defp sources(root, globs) do
    for file <- Gatehouse.SourceRules.listed(root, globs),
        do: {file, File.read!(Path.join(root, file))}
  end

  defp writes(source) do
    encoder = &{:ok, {:__block__, &2, [&1]}}

    case Code.string_to_quoted(source, emit_warnings: false, literal_encoder: encoder) do
      {:ok, ast} ->
        for {module, body} <- bodies(ast),
            writer?(body),
            {path, line} <- literals(body),
            do: {module, path, line}

      {:error, _} ->
        []
    end
  end

  defp bodies(ast) do
    {_, acc} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _, [{:__aliases__, _, parts}, [{_, body}]]} = node, acc ->
          {node, [{Enum.map_join(parts, ".", &to_string/1), body} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(acc)
  end

  defp writer?(body) do
    {_, found} =
      Macro.prewalk(body, false, fn
        {:defmodule, _, _}, found ->
          {nil, found}

        {{:., _, [{:__aliases__, _, [:File]}, fun]}, _, _} = node, _found when fun in @writes ->
          {node, true}

        {{:., _, [{:__aliases__, _, [:File]}, fun]}, _, args} = node, found when fun in @opens ->
          {node, found or Enum.any?(args, &opens_for_write?/1)}

        node, found ->
          {node, found}
      end)

    found
  end

  defp opens_for_write?({:__block__, _, [modes]}) when is_list(modes),
    do: Enum.any?(modes, &(unwrap(&1) in [:write, :append]))

  defp opens_for_write?(_), do: false

  defp unwrap({:__block__, _, [value]}), do: value
  defp unwrap(value), do: value

  defp literals(body) do
    {_, acc} =
      Macro.prewalk(body, [], fn
        {:defmodule, _, _}, acc ->
          {nil, acc}

        {:__block__, meta, [value]} = node, acc when is_binary(value) ->
          {node, literal(value, meta, acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(acc)
  end

  defp literal(value, meta, acc) do
    if Regex.match?(@store_file, value), do: [{value, meta[:line] || 0} | acc], else: acc
  end

  defp claims?(row, path) do
    row.path != "" and
      (Path.basename(row.path) == Path.basename(path) or
         Gatehouse.Glob.match?(row.path, path))
  end

  defp shared(rows) do
    for {path, [_, _ | _] = same} <- Enum.group_by(rows, & &1.path),
        file?(path),
        do: "#{path} is claimed by stores #{Enum.map_join(same, " and ", & &1.id)}"
  end

  defp tracked(root, rows) do
    for %{class: class} = row <- rows,
        class in ~w(local telemetry),
        repo_relative?(row.path),
        file <- git_files(root, row.path),
        do:
          "store #{row.id} (#{class}) is tracked by git at #{file}; #{class} state is never tracked"
  end

  defp git_files(root, glob) do
    case System.cmd("git", ["-C", root, "ls-files", "--", ":(glob)" <> glob],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp file?(path), do: path != "" and not String.starts_with?(path, "table:")

  defp repo_relative?(path),
    do: file?(path) and not String.starts_with?(path, ["/", "~", "$", "<"])
end
