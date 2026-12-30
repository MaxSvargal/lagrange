defmodule Gatehouse.Doctests do
  @moduledoc """
  Doctests are for pure functions, and every declared one runs
  (`verification/FR-1251`).

  A `doctest` is refused when a function whose doc it runs calls a repo, an
  Ash action, a process message, the clock or the file system, itself or
  through its module's own functions, as the compiled calls say. A module
  whose docs hold `iex>` is named by a `doctest` in its package's suite, or
  listed with a reason.

  The `doctests:` section of `.gatehouse.exs`: `projects:` (globs of the
  project directories, each compiled under its directory's name; the
  project itself by default) and `listed:` (`{Module, reason}` pairs).
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.CodeLinks.Bytecode
  alias Gatehouse.{CompiledApps, Config, Finding}

  @defaults [projects: [], listed: []]

  @ash ~r/\A(?:create|read|get|update|destroy|bulk_create|bulk_update|bulk_destroy|run_action|load|count|sum|avg|min|max|first|list|exists\?|aggregate|stream|transact|transaction)!?\z/

  @clock %{
    DateTime => [:utc_now, :now, :now!],
    NaiveDateTime => [:utc_now, :local_now],
    Date => [:utc_today],
    Time => [:utc_now],
    System => [:system_time, :monotonic_time, :os_time],
    :erlang => [:now, :system_time, :monotonic_time, :localtime, :universaltime],
    :os => [:timestamp, :system_time]
  }

  @messages %{
    Process => [:send, :send_after],
    :erlang => [:send, :send_after, :send_nosuspend, :!, :spawn, :spawn_link],
    Kernel => [:send]
  }

  @servers [GenServer, Agent, Task, Task.Supervisor, :gen_server]
  @files [File, File.Stream, :file, :prim_file]

  @type unit :: %{
          package: String.t(),
          beams: [Path.t()],
          tests: [{Path.t(), String.t()}],
          listed: [{module(), String.t()}]
        }

  @impl true
  def findings(root) do
    settings = settings(root)
    Enum.flat_map(units(root, settings), &check/1)
  end

  defp units(root, settings) do
    for app <- CompiledApps.list(root, settings[:projects]) do
      glob = Path.join(app.dir, "test/**/*_test.exs") |> String.replace_prefix("./", "")

      %{
        package: app.dir,
        beams: app.beams,
        tests:
          for(
            rel <- Gatehouse.SourceRules.listed(root, [glob], excluded: true),
            do: {rel, File.read!(Path.join(root, rel))}
          ),
        listed: settings[:listed]
      }
    end
  end

  @doc "The findings of one package: its impure doctests and its examples no doctest runs."
  @spec check(unit()) :: [Finding.t()]
  def check(unit) do
    doctests = Enum.flat_map(unit.tests, &doctests/1)
    run = Enum.group_by(doctests, & &1.module)

    examples =
      for beam <- unit.beams,
          %{module: module, examples: [_ | _]} = m <- [examples(beam)],
          written?(beam) do
        {module, Map.put(m, :beam, beam)}
      end

    for {module, found} <- Enum.sort_by(examples, &inspect(elem(&1, 0))),
        finding <- judge(unit, module, found, run[inspect(module)]),
        do: finding
  end

  defp judge(unit, module, _found, nil) do
    reason = for {^module, reason} <- unit.listed, String.trim(reason) != "", do: reason

    if reason == [],
      do: [
        finding(
          unit.package,
          "#{inspect(module)} has `iex>` examples and no doctest of it: add `doctest " <>
            "#{inspect(module)}` to the package's suite, or list it with a reason"
        )
      ],
      else: []
  end

  defp judge(_unit, module, %{examples: examples, beam: beam}, doctests) do
    case calls(beam) do
      nil -> [unread(module, hd(doctests))]
      calls -> impure(calls, module, examples, doctests)
    end
  end

  defp impure(calls, module, examples, doctests) do
    for doctest <- doctests,
        {name, arity} = function <- examples,
        runs?(doctest, function),
        impure = reached(calls, function),
        impure != [] do
      finding(
        doctest.file,
        "doctest #{inspect(module)}: #{name}/#{arity} reaches #{Enum.join(impure, ", ")}; " <>
          "a doctest runs pure functions only"
      )
    end
  end

  defp unread(module, doctest) do
    message =
      "doctest #{inspect(module)}: its bytecode holds no definitions, so no call was checked; " <>
        "compile it with debug_info"

    %{finding(doctest.file, message) | advisory: true}
  end

  defp runs?(%{only: only}, function) when is_list(only), do: function in only
  defp runs?(%{except: except}, function), do: function not in except

  defp module_of(beam) do
    case :beam_lib.info(String.to_charlist(beam)) do
      info when is_list(info) -> Keyword.fetch(info, :module)
      _unreadable -> :error
    end
  end

  defp finding(file, message),
    do: %Finding{rule: "doctests", file: file, line: nil, message: message}

  # The functions of a module whose docs hold an example: a function's own
  # doc, or the functions an example of the moduledoc names.
  defp examples(beam) do
    with {:docs_v1, _, _, _, moduledoc, _, entries} <- Code.fetch_docs(beam),
         {:ok, module} <- module_of(beam) do
      own =
        for {{kind, name, arity}, _, _, doc, _} <- entries,
            kind in [:function, :macro],
            example?(doc),
            do: {name, arity}

      named =
        for {{:function, name, arity}, _, _, _doc, _} <- entries,
            named?(moduledoc, name),
            do: {name, arity}

      %{module: module, examples: Enum.uniq(own ++ named)}
    else
      _no_docs -> nil
    end
  end

  # A `use` can bring examples of its own; the module's source then holds none.
  defp written?(beam) do
    with {:ok, {_module, [compile_info: info]}} <-
           :beam_lib.chunks(String.to_charlist(beam), [:compile_info]),
         {:ok, text} <- File.read(List.to_string(info[:source] || ~c"")) do
      text =~ "iex>"
    else
      _no_source -> true
    end
  end

  defp example?(%{"en" => text}), do: text =~ "iex>"
  defp example?(_none), do: false

  defp named?(%{"en" => text}, name) do
    Enum.any?(String.split(text, "\n"), fn line ->
      line =~ "iex>" and line =~ ~r/(?<![\w!?])#{Regex.escape(to_string(name))}\(/
    end)
  end

  defp named?(_none, _name), do: false

  # `%{{name, arity} => [call]}`: a local call as `{name, arity}`, another as its
  # name; `nil` when the bytecode holds no definitions.
  defp calls(beam) do
    with %{module: module, definitions: definitions} = map <-
           beam |> File.read!() |> Bytecode.read() do
      none = Map.new(definitions, fn {function, _kind, _meta, _clauses} -> {function, []} end)

      for item <- Bytecode.found(module, map),
          {{_, name, arity}, call} <- called(item, module),
          reduce: none,
          do: (calls -> Map.update!(calls, {name, arity}, &[call | &1]))
    end
  end

  defp called({:checked, _from, found}, module), do: Enum.flat_map(found, &called(&1, module))
  defp called({:receive, from}, _module), do: [{from, {:receive}}]

  defp called({kind, from, {module, name, arity}, _line}, module) when kind in [:call, :super],
    do: [{from, {:local, {name, arity}}}]

  defp called({:call, from, {remote, name, _arity}, _line}, _module),
    do: [{from, {:remote, remote, name}}]

  defp called(_item, _module), do: []

  defp reached(calls, function), do: reached(calls, [function], MapSet.new(), [])

  defp reached(_calls, [], _seen, impure), do: impure |> Enum.uniq() |> Enum.sort()

  defp reached(calls, [function | rest], seen, impure) do
    if MapSet.member?(seen, function) do
      reached(calls, rest, seen, impure)
    else
      found = Map.get(calls, function, [])
      next = for {:local, local} <- found, Map.has_key?(calls, local), do: local
      named = for call <- found, name = impure(call), do: name
      reached(calls, next ++ rest, MapSet.put(seen, function), named ++ impure)
    end
  end

  defp impure({:receive}), do: "receive"

  defp impure({:remote, module, name}),
    do: if(impure?(module, name), do: "#{inspect(module)}.#{name}")

  defp impure(_local), do: nil

  defp impure?(Ash, name), do: Regex.match?(@ash, to_string(name))
  defp impure?(Ash.Seed, _name), do: true
  defp impure?(module, _name) when module in @servers or module in @files, do: true

  defp impure?(module, name) do
    name in Map.get(@clock, module, []) or name in Map.get(@messages, module, []) or repo?(module)
  end

  defp repo?(module) do
    case Atom.to_string(module) do
      "Elixir." <> name -> name |> String.split(".") |> List.last() |> String.ends_with?("Repo")
      _erlang -> false
    end
  end

  # The `doctest` lines of a test file, their module read through its aliases.
  defp doctests({file, text}) do
    case if(text =~ "doctest", do: Code.string_to_quoted(text), else: :none) do
      {:ok, ast} ->
        {_ast, {_aliases, found}} =
          Macro.prewalk(ast, {%{}, []}, &doctest(&1, &2, file))

        found

      _other ->
        []
    end
  end

  defp doctest(
         {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, names}]} = node,
         acc,
         _file
       ) do
    {aliases, found} = acc
    added = for {:__aliases__, _, parts} <- names, do: {[List.last(parts)], base ++ parts}
    {node, {Map.merge(aliases, Map.new(added)), found}}
  end

  defp doctest({:alias, _, [{:__aliases__, _, parts} | opts]} = node, {aliases, found}, _file) do
    short =
      case opts do
        [[as: {:__aliases__, _, as}]] -> as
        _none -> [List.last(parts)]
      end

    {node, {Map.put(aliases, short, parts), found}}
  end

  defp doctest({:doctest, _, [{:__aliases__, _, parts} | opts]} = node, {aliases, found}, file) do
    [head | rest] = parts
    full = Map.get(aliases, [head], [head]) ++ rest
    opts = List.first(opts) || []

    doctest = %{
      file: file,
      module: Enum.join(full, "."),
      only: opts[:only],
      except: opts[:except] || []
    }

    {node, {aliases, [doctest | found]}}
  end

  defp doctest(node, acc, _file), do: {node, acc}

  defp settings(root),
    do: :doctests |> Config.section(root) |> Keyword.validate!(@defaults)
end
