defmodule Gatehouse.Review.Blast do
  @moduledoc """
  The blast source of `mix gatehouse.review` (`verification/FR-906`): each
  published function (a `fun` row of its package's `api.snapshot` at the
  base) the diff removes or changes the arity of, with one finding per file
  that still calls it, and each one whose body the diff touches, with one
  finding at its definition naming its callers.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Review.Source

  alias Gatehouse.Mutation.Scope
  alias Gatehouse.Review.{Diff, Finding}

  @callers_named 5

  @impl true
  def name, do: :blast

  @impl true
  def run(%Diff{} = diff, _opts) do
    published = published(diff)
    {removed, touched} = diff |> Diff.files() |> Enum.filter(&elixir?/1) |> changed(diff)
    removed = Enum.filter(removed, &published?(published, &1))
    touched = Enum.filter(touched, &published?(published, &1))

    if removed == [] and touched == [] do
      {:ok, []}
    else
      calls = calls(diff.root, Enum.map(removed ++ touched, & &1.mfa))

      {:ok,
       Enum.flat_map(removed, &removed_findings(&1, calls)) ++
         Enum.flat_map(touched, &touched_finding(&1, calls))}
    end
  end

  defp elixir?(file), do: Path.extname(file) == ".ex"

  defp changed(files, diff) do
    Enum.reduce(files, {[], []}, fn file, {removed, touched} ->
      {before, _} = diff |> Diff.at_base(file) |> functions(file)
      path = Path.join(diff.root, file)

      {now, clauses} =
        if File.regular?(path), do: functions(File.read!(path), file), else: {%{}, []}

      lines = Map.get(diff.lines, file, [])

      gone =
        for {mfa, first} <- before,
            not Map.has_key?(now, mfa),
            do: %{mfa: mfa, file: file, line: first}

      edited =
        for {clause, mfas} <- clauses,
            lines != [] and Scope.touched?(clause, lines),
            mfa <- mfas,
            Map.has_key?(before, mfa),
            uniq: true,
            do: %{mfa: mfa, file: file, line: clause.first}

      {removed ++ gone, touched ++ Enum.uniq_by(edited, & &1.mfa)}
    end)
  end

  defp functions(nil, _file), do: {%{}, []}

  defp functions(source, file) do
    defaults = defaults(source)

    clauses =
      for clause <- Scope.clauses_in(source, file), clause.kind == :def do
        lowest = clause.arity - Map.get(defaults, {clause.name, clause.arity}, 0)
        {clause, for(a <- lowest..clause.arity//1, do: {clause.module, clause.name, a})}
      end

    mfas =
      for {clause, mfas} <- clauses, mfa <- mfas, reduce: %{} do
        acc -> Map.put_new(acc, mfa, clause.first)
      end

    {mfas, clauses}
  end

  defp defaults(source) do
    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        {_, acc} =
          Macro.prewalk(ast, %{}, fn
            {:def, _, [head | _]} = node, acc ->
              case head do
                {:when, _, [{name, _, args} | _]} when is_atom(name) and is_list(args) ->
                  {node, count_defaults(acc, name, args)}

                {name, _, args} when is_atom(name) and is_list(args) ->
                  {node, count_defaults(acc, name, args)}

                _ ->
                  {node, acc}
              end

            node, acc ->
              {node, acc}
          end)

        acc

      {:error, _} ->
        %{}
    end
  end

  defp count_defaults(acc, name, args) do
    case Enum.count(args, &match?({:\\, _, _}, &1)) do
      0 -> acc
      n -> Map.update(acc, {name, length(args)}, n, &max(&1, n))
    end
  end

  defp published?(published, %{mfa: {m, f, a}, file: file}),
    do:
      MapSet.member?(
        Map.get(published, package_of(published, file), MapSet.new()),
        "fun #{inspect(m)}.#{f}/#{a}"
      )

  defp package_of(published, file),
    do: file |> ancestors() |> Enum.find(&Map.has_key?(published, &1))

  defp ancestors(file) do
    case Path.dirname(file) do
      "." -> ["."]
      dir -> [dir | ancestors(dir)]
    end
  end

  defp published(diff) do
    diff
    |> Diff.files()
    |> Enum.flat_map(&ancestors/1)
    |> Enum.uniq()
    |> Enum.flat_map(fn dir ->
      snapshot = if dir == ".", do: "api.snapshot", else: Path.join(dir, "api.snapshot")

      case Diff.at_base(diff, snapshot) do
        nil ->
          []

        text ->
          [
            {dir,
             text
             |> String.split("\n")
             |> Enum.filter(&String.starts_with?(&1, "fun "))
             |> MapSet.new()}
          ]
      end
    end)
    |> Map.new()
  end

  defp removed_findings(%{mfa: {m, f, a} = mfa, file: file}, calls) do
    for {caller, line} <- Map.get(calls, mfa, []), caller != file do
      Finding.new!(
        source: :blast,
        rule: "blast.removed",
        file: caller,
        line: line,
        claim:
          "calls #{inspect(m)}.#{f}/#{a}, published from #{file}, which this diff removes or changes the arity of.",
        failure:
          "the call no longer resolves: it fails to compile, or raises UndefinedFunctionError at run time.",
        fix: "update this call to the new signature, or keep #{f}/#{a} with a deprecation."
      )
    end
  end

  defp touched_finding(%{mfa: {m, f, a} = mfa, file: file, line: line}, calls) do
    callers =
      calls
      |> Map.get(mfa, [])
      |> Enum.map(&elem(&1, 0))
      |> Enum.reject(&(&1 == file))
      |> Enum.uniq()

    if callers == [] do
      []
    else
      {named, rest} = Enum.split(callers, @callers_named)

      [
        Finding.new!(
          source: :blast,
          rule: "blast.changed",
          file: file,
          line: line,
          claim:
            "changes the published #{inspect(m)}.#{f}/#{a}, called from #{length(callers)} file(s): " <>
              Enum.join(named, ", ") <>
              if(rest == [], do: ".", else: " and #{length(rest)} more."),
          failure:
            "a caller relying on the old result or raise now gets the new one, and only its own tests would notice."
        )
      ]
    end
  end

  @doc """
  `%{mfa => [{file, line}]}`: the first call or capture of each of `mfas` in
  each Elixir file under `root`, through an `alias` or a pipe.
  """
  @spec calls(Path.t(), [mfa()]) :: %{mfa() => [{Path.t(), pos_integer()}]}
  def calls(root, mfas) do
    wanted = MapSet.new(mfas)
    names = mfas |> Enum.map(fn {_, f, _} -> Atom.to_string(f) end) |> Enum.uniq()

    root
    |> sources()
    |> Enum.filter(fn file ->
      text = File.read!(Path.join(root, file))
      Enum.any?(names, &String.contains?(text, &1))
    end)
    |> Enum.flat_map(fn file ->
      for {mfa, line} <- file_calls(root, file),
          MapSet.member?(wanted, mfa),
          do: {mfa, {file, line}}
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {mfa, places} -> {mfa, places |> Enum.uniq_by(&elem(&1, 0)) |> Enum.sort()} end)
  end

  defp sources(root) do
    {out, 0} =
      System.cmd("git", ~w(ls-files --cached --others --exclude-standard -- *.ex *.exs), cd: root)

    out |> String.split("\n", trim: true) |> Enum.filter(&File.regular?(Path.join(root, &1)))
  end

  defp file_calls(root, file) do
    case root |> Path.join(file) |> File.read!() |> Code.string_to_quoted(emit_warnings: false) do
      {:ok, ast} ->
        aliases = aliases(ast)

        {_, found} =
          Macro.prewalk(ast, [], fn
            {:&, _, [{:/, _, [{{:., meta, [mod, f]}, _, []}, a]}]}, acc
            when is_atom(f) and is_integer(a) ->
              {:ok, add(acc, mod, f, a, meta, aliases)}

            {:|>, m, [left, {{:., meta, [mod, f]}, _, args}]}, acc
            when is_atom(f) and is_list(args) ->
              {{:|>, m, [left, args]}, add(acc, mod, f, length(args) + 1, meta, aliases)}

            {{:., meta, [mod, f]}, _, args} = node, acc when is_atom(f) and is_list(args) ->
              {node, add(acc, mod, f, length(args), meta, aliases)}

            node, acc ->
              {node, acc}
          end)

        Enum.reverse(found)

      {:error, _} ->
        []
    end
  end

  defp add(acc, {:__aliases__, _, [head | rest] = parts}, f, a, meta, aliases)
       when is_atom(head) do
    parts = if Map.has_key?(aliases, head), do: aliases[head] ++ rest, else: parts

    case Enum.all?(parts, &is_atom/1) && known_module(parts) do
      nil -> acc
      false -> acc
      module -> [{{module, f, a}, meta[:line] || 1} | acc]
    end
  end

  defp add(acc, _mod, _f, _a, _meta, _aliases), do: acc

  defp known_module(parts) do
    String.to_existing_atom("Elixir." <> Enum.map_join(parts, ".", &Atom.to_string/1))
  rescue
    ArgumentError -> nil
  end

  defp aliases(ast) do
    {_, acc} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, parts}]} = node, acc when is_atom(hd(parts)) ->
          {node, Map.put(acc, List.last(parts), parts)}

        {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [name]}]]} = node, acc
        when is_atom(hd(parts)) ->
          {node, Map.put(acc, name, parts)}

        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes}]} = node, acc
        when is_atom(hd(base)) ->
          {node,
           for(
             {:__aliases__, _, parts} <- suffixes,
             reduce: acc,
             do: (acc -> Map.put(acc, List.last(parts), base ++ parts))
           )}

        node, acc ->
          {node, acc}
      end)

    acc
  end
end
