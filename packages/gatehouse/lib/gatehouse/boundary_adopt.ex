defmodule Gatehouse.BoundaryAdopt do
  @moduledoc """
  Puts every module of a Mix project in a boundary (`verification/FR-092`).

  `run/2` enables the boundary compiler in the project's `mix.exs`, compiles
  it with `--force` in dev and test, plans one declaration per module the
  compiler reports, writes them and compiles again. The plan is data: a
  namespace root with reported modules under it takes
  `use Boundary, check: [in: false, out: false]`, a module alone takes
  `top_level?: true` as well, and a Mix task takes `classify_to:` the boundary
  its name shares the longest prefix with, else the largest one. A root that
  uses `Ash.Domain` takes the `wrapper:` form (`use Wrapper, ash: [...],
  boundary: [...]`); one that uses `Ash.Resource`, or has no `defmodule ... do`
  line in its file, is listed and left unedited.
  """

  @opt_out "check: [in: false, out: false]"
  @warning ~r/warning: (\S+) is not included in any boundary\n\s+(\S+?):\d+/
  @dependency ~s({:boundary, "~> 0.10", runtime: false})

  @type found :: {module :: String.t(), file :: String.t()}
  @type edit :: %{
          file: String.t(),
          module: String.t(),
          line: pos_integer(),
          indent: non_neg_integer(),
          kind: :root | :stray | :task,
          target: String.t() | nil,
          covers: pos_integer(),
          wrap:
            nil
            | %{
                wrapper: String.t(),
                first: pos_integer(),
                last: pos_integer(),
                ash: String.t() | nil
              }
        }
  @type plan :: %{
          edits: [edit()],
          unplaced: [{String.t(), String.t(), String.t()}],
          hints: [{String.t(), pos_integer()}]
        }

  @doc "The modules the compile `output` reports outside every boundary, for the project `app`."
  @spec unclassified(String.t(), String.t()) :: [found()]
  def unclassified(output, app) do
    output
    |> String.split(~r/^==> /m)
    |> Enum.with_index()
    |> Enum.filter(fn {section, index} ->
      index == 0 or String.starts_with?(section, app <> "\n")
    end)
    |> Enum.flat_map(fn {section, _} ->
      for [_, module, file] <- Regex.scan(@warning, section), do: {module, file}
    end)
    |> Enum.uniq_by(&elem(&1, 0))
  end

  @doc "The declarations that place the `found` modules, given the project's `sources` (`path => text`)."
  @spec plan([found()], %{String.t() => String.t()}, keyword()) :: plan()
  def plan(found, sources, opts \\ []) do
    wrapper = opts[:wrapper]
    entries = for {file, text} <- sources, entry <- modules(text), do: Map.put(entry, :file, file)
    located = Map.new(found, fn {module, file} -> {module, locate(entries, module, file)} end)

    {tasks, others} =
      Enum.split_with(found, fn {module, _} -> String.starts_with?(module, "Mix.Tasks.") end)

    editable =
      for {module, _} <- others,
          match?(%{editable?: true}, located[module]),
          into: MapSet.new(),
          do: module

    {anchored, lost} =
      Enum.split_with(others, fn {module, _} -> anchor(module, editable) end)

    groups = Enum.group_by(anchored, fn {module, _} -> anchor(module, editable) end)

    {placed, refused} =
      groups
      |> Enum.map(fn {anchor, members} -> declare(located[anchor], length(members), wrapper) end)
      |> Enum.split_with(&is_map/1)

    boundaries =
      Enum.map(placed, &{&1.module, &1.covers}) ++
        for entry <- entries, entry.boundary?, do: {entry.module, 0}

    {classified, homeless} =
      tasks
      |> Enum.map(fn {module, file} -> classify(located[module], module, file, boundaries) end)
      |> Enum.split_with(&is_map/1)

    unplaced =
      Enum.map(lost, fn {module, file} ->
        {module, file, "no `defmodule #{module} do` to edit"}
      end)

    known = MapSet.new(boundaries, &elem(&1, 0))

    dangling =
      for entry <- entries,
          target <- entry.classifies,
          not MapSet.member?(known, target),
          do:
            {entry.module, entry.file, "classify_to #{target} names no boundary in this project"}

    %{
      edits: Enum.sort_by(placed ++ classified, & &1.module),
      unplaced: Enum.sort(unplaced ++ refused ++ homeless ++ dangling),
      hints: hints(placed, entries)
    }
  end

  defp locate(entries, module, file),
    do: Enum.find(entries, &(&1.module == module and &1.file == file))

  defp anchor(module, editable) do
    parts = String.split(module, ".")

    Enum.find_value(1..length(parts), fn n ->
      prefix = parts |> Enum.take(n) |> Enum.join(".")
      if MapSet.member?(editable, prefix), do: prefix
    end)
  end

  defp declare(%{ash: :resource} = entry, covers, _wrapper),
    do:
      {entry.module, entry.file,
       "uses Ash.Resource; place its boundary by hand (covers #{covers})"}

  defp declare(%{ash: %{}} = entry, covers, nil),
    do:
      {entry.module, entry.file,
       "uses Ash.Domain and no wrapper is configured; place its boundary by hand (covers #{covers})"}

  defp declare(entry, covers, wrapper) do
    wrap = with %{} = ash <- entry.ash, do: Map.put(ash, :wrapper, wrapper)
    edit(entry, if(covers > 1, do: :root, else: :stray), nil, covers, wrap)
  end

  defp classify(%{editable?: true} = entry, module, _file, [_ | _] = boundaries) do
    parts = module |> String.split(".") |> Enum.drop(2) |> Enum.drop(-1)

    {target, _} =
      Enum.min_by(boundaries, fn {name, covers} ->
        {-common(String.split(name, "."), parts), -covers, name}
      end)

    edit(entry, :task, target, 1, nil)
  end

  defp classify(%{editable?: true}, module, file, []),
    do: {module, file, "no boundary in the project to classify it to"}

  defp classify(_entry, module, file, _boundaries),
    do: {module, file, "no `defmodule #{module} do` to edit"}

  defp common([a | as], [a | bs]), do: 1 + common(as, bs)
  defp common(_, _), do: 0

  defp edit(entry, kind, target, covers, wrap) do
    %{
      file: entry.file,
      module: entry.module,
      line: entry.body_line,
      indent: entry.indent,
      kind: kind,
      target: target,
      covers: covers,
      wrap: wrap
    }
  end

  defp hints(placed, entries) do
    defined = MapSet.new(entries, & &1.module)

    placed
    |> Enum.map(&(&1.module |> String.split(".") |> Enum.drop(-1) |> Enum.join(".")))
    |> Enum.reject(&(&1 == "" or MapSet.member?(defined, &1) or nests_boundary?(entries, &1)))
    |> Enum.frequencies()
    |> Enum.filter(fn {_, count} -> count > 1 end)
    |> Enum.sort()
  end

  defp nests_boundary?(entries, namespace),
    do: Enum.any?(entries, &(&1.boundary? and String.starts_with?(&1.module, namespace <> ".")))

  defp modules(text) do
    case Code.string_to_quoted(text, columns: true) do
      {:ok, ast} -> ast |> walk(nil, []) |> Enum.reverse() |> Enum.map(&describe(&1, text))
      {:error, _} -> []
    end
  end

  defp walk({:defmodule, meta, [{:__aliases__, _, parts}, [{:do, body}]]}, parent, acc) do
    case name(parts, parent) do
      nil -> walk(body, parent, acc)
      name -> walk(body, name, [{name, meta, body} | acc])
    end
  end

  defp walk({_, _, args}, parent, acc) when is_list(args), do: walk(args, parent, acc)
  defp walk({a, b}, parent, acc), do: walk(b, parent, walk(a, parent, acc))

  defp walk(list, parent, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, parent, &2))

  defp walk(_other, _parent, acc), do: acc

  defp name([{:__MODULE__, _, _} | rest], parent) when is_binary(parent), do: name(rest, parent)

  defp name(parts, parent) do
    if parts != [] and Enum.all?(parts, &is_atom/1) do
      Enum.join(if(parent, do: [parent | parts], else: parts), ".")
    end
  end

  defp describe({name, meta, body}, text) do
    lines = String.split(text, "\n")
    statements = statements(body)

    %{
      module: name,
      line: meta[:line],
      body_line: after_moduledoc(statements, lines, meta[:line]),
      indent: meta[:column] - 1,
      editable?: Regex.match?(~r/\bdo\s*(#.*)?$/, Enum.at(lines, meta[:line] - 1)),
      boundary?: Enum.any?(statements, &boundary?/1),
      classifies: Enum.flat_map(statements, &classifies/1),
      ash: Enum.find_value(statements, &ash(&1, lines))
    }
  end

  defp after_moduledoc([{:@, meta, [{:moduledoc, _, _}]} | _], lines, _line) do
    first = meta[:line]

    Enum.find(first..length(lines), first, fn last ->
      match?(
        {:ok, _},
        lines |> Enum.slice((first - 1)..(last - 1)) |> Enum.join("\n") |> Code.string_to_quoted()
      )
    end)
  end

  defp after_moduledoc(_statements, _lines, line), do: line

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp boundary?({:use, _, [{:__aliases__, _, [:Boundary]} | opts]}),
    do: not Keyword.has_key?(List.first(opts) || [], :classify_to)

  defp boundary?({:use, _, [{:__aliases__, _, _} | [opts | _]]}) when is_list(opts),
    do: Keyword.has_key?(opts, :boundary)

  defp boundary?(_statement), do: false

  defp classifies({:use, _, [{:__aliases__, _, [:Boundary]}, opts | _]}) when is_list(opts) do
    case Keyword.get(opts, :classify_to) do
      {:__aliases__, _, parts} -> [Enum.map_join(parts, ".", &to_string/1)]
      _ -> []
    end
  end

  defp classifies(_statement), do: []

  defp ash({:use, _, [{:__aliases__, _, [:Ash, :Resource]} | _]}, _lines), do: :resource

  defp ash({:use, meta, [{:__aliases__, _, [:Ash, :Domain]} | opts]}, lines) do
    first = meta[:line]

    last =
      Enum.find(first..length(lines), fn last ->
        match?(
          {:ok, _},
          lines
          |> Enum.slice((first - 1)..(last - 1))
          |> Enum.join("\n")
          |> Code.string_to_quoted()
        )
      end)

    ash =
      with [options | _] when options != [] <- opts,
           do: Macro.to_string(options),
           else: (_ -> nil)

    %{first: first, last: last, ash: ash}
  end

  defp ash(_statement, _lines), do: nil

  defp declaration(%{kind: :task, target: target}), do: ["use Boundary, classify_to: #{target}"]

  defp declaration(%{wrap: %{wrapper: wrapper, ash: ash}} = edit) do
    ash = if ash, do: ["  ash: #{ash},"], else: []
    ["use #{wrapper},"] ++ ash ++ ["  boundary: [#{options(edit.kind)}]"]
  end

  defp declaration(edit), do: ["use Boundary, #{options(edit.kind)}"]

  defp options(:root), do: @opt_out
  defp options(:stray), do: "top_level?: true, " <> @opt_out

  @doc "`text` with each of `edits` written into it."
  @spec apply_edits(String.t(), [edit()]) :: String.t()
  def apply_edits(text, edits) do
    edits
    |> Enum.sort_by(&if(&1.wrap, do: &1.wrap.first, else: &1.line + 1), :desc)
    |> Enum.reduce(String.split(text, "\n"), fn edit, lines ->
      indented = Enum.map(declaration(edit), &(String.duplicate(" ", edit.indent + 2) <> &1))

      case edit.wrap do
        nil ->
          List.insert_at(lines, edit.line, indented) |> List.flatten()

        %{first: first, last: last} ->
          Enum.take(lines, first - 1) ++ indented ++ Enum.drop(lines, last)
      end
    end)
    |> Enum.join("\n")
  end

  @doc """
  `mix_exs` with the boundary compiler and dependency added where missing,
  and which of `:compiler` and `:dependency` it added.
  """
  @spec enable(String.t()) :: {String.t(), [:compiler | :dependency]}
  def enable(mix_exs) do
    {text, compiler} = compiler(mix_exs)
    {text, dependency} = dependency(text)
    {text, compiler ++ dependency}
  end

  defp compiler(text) do
    cond do
      Regex.match?(~r/compilers:[^\n]*:boundary\b/, text) ->
        {text, []}

      Regex.match?(~r/compilers:\s*Mix\.compilers\(\)/, text) ->
        {Regex.replace(
           ~r/compilers:\s*Mix\.compilers\(\)/,
           text,
           "compilers: [:boundary | Mix.compilers()]",
           global: false
         ), [:compiler]}

      Regex.match?(~r/compilers:\s*\[/, text) ->
        {Regex.replace(~r/compilers:\s*\[/, text, "compilers: [:boundary, ", global: false),
         [:compiler]}

      Regex.match?(~r/^[ \t]*deps: /m, text) ->
        {Regex.replace(
           ~r/^([ \t]*)(deps: )/m,
           text,
           "\\1compilers: [:boundary | Mix.compilers()],\n\\1\\2",
           global: false
         ), [:compiler]}

      true ->
        {text, []}
    end
  end

  defp dependency(text) do
    cond do
      String.contains?(text, "{:boundary,") ->
        {text, []}

      Regex.match?(~r/defp? deps do\s*\n\s*\[[ \t]*\n/, text) ->
        {Regex.replace(
           ~r/(defp? deps do\s*\n\s*\[[ \t]*\n)([ \t]*)/,
           text,
           "\\1\\2#{@dependency},\n\\2",
           global: false
         ), [:dependency]}

      Regex.match?(~r/defp? deps do\s*\n\s*\[/, text) ->
        {Regex.replace(~r/(defp? deps do\s*\n\s*\[)/, text, "\\1#{@dependency}, ", global: false),
         [:dependency]}

      true ->
        {text, []}
    end
  end

  @doc """
  Adopts the project at `dir`. Options: `dry_run:` plans and restores
  `mix.exs`, `env:` adds to each compile's environment, `wrapper:` is the
  `Ash.Domain` wrapper, and `via:` compiles it as a dependency of the
  project at that directory (`mix deps.compile <app> --force`) instead of
  on its own.
  """
  @spec run(String.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def run(dir, opts \\ []) do
    mix_path = Path.join(dir, "mix.exs")
    original = File.read!(mix_path)
    {enabled, mix_exs} = enable(original)
    app = with [_, app] <- Regex.run(~r/app:\s*:(\w+)/, original), do: app, else: (_ -> "")
    File.write!(mix_path, enabled)

    try do
      with {:ok, found} <- compile(dir, app, opts) do
        sources = sources(dir, found)
        plan = plan(found, sources, wrapper: opts[:wrapper])

        result =
          Map.merge(plan, %{mix_exs: mix_exs, dry_run: opts[:dry_run] == true, remaining: found})

        if result.dry_run do
          {:ok, result}
        else
          write(dir, sources, plan.edits)

          with {:ok, remaining} <- recompile(dir, app, opts, plan.edits),
               do: {:ok, %{result | remaining: remaining}}
        end
      end
    after
      if opts[:dry_run], do: File.write!(mix_path, original)
    end
  end

  defp recompile(_dir, _app, _opts, []), do: {:ok, []}
  defp recompile(dir, app, opts, _edits), do: compile(dir, app, opts)

  defp compile(dir, app, opts) do
    {args, cd} =
      if opts[:via],
        do: {["deps.compile", app, "--force"], opts[:via]},
        else: {["compile", "--force"], dir}

    Enum.reduce_while(["dev", "test"], {:ok, []}, fn mix_env, {:ok, acc} ->
      case System.cmd("mix", args,
             cd: cd,
             env: [{"MIX_ENV", mix_env} | opts[:env] || []],
             stderr_to_stdout: true
           ) do
        {out, 0} ->
          {:cont, {:ok, Enum.uniq_by(acc ++ unclassified(out, app), &elem(&1, 0))}}

        {out, _} ->
          {:halt,
           {:error,
            "mix #{Enum.join(args, " ")} (#{mix_env}) failed in #{cd}:\n" <> out <> via_hint(out)}}
      end
    end)
  end

  defp via_hint(out) do
    if String.contains?(out, "Unknown dependency"),
      do: "\n--via host does not depend on the project in this env; pick a host that does\n",
      else: ""
  end

  defp sources(dir, found) do
    files =
      Path.wildcard(Path.join(dir, "{lib,test_kit,dev,test}/**/*.ex"))
      |> Enum.map(&Path.relative_to(&1, dir))

    (files ++ Enum.map(found, &elem(&1, 1)))
    |> Enum.uniq()
    |> Enum.filter(&File.regular?(Path.join(dir, &1)))
    |> Map.new(&{&1, File.read!(Path.join(dir, &1))})
  end

  defp write(dir, sources, edits) do
    for {file, edits} <- Enum.group_by(edits, & &1.file),
        do: File.write!(Path.join(dir, file), apply_edits(sources[file], edits))
  end

  @doc "The report of a `run/2` result."
  @spec render(map()) :: String.t()
  def render(result) do
    mix_exs = for change <- result.mix_exs, do: "  mix.exs  #{change}\n"

    edits =
      for edit <- result.edits, do: "  #{edit.file}  #{edit.module}  #{describe_edit(edit)}\n"

    unplaced =
      for {module, file, reason} <- result.unplaced, do: "  #{file}  #{module}  #{reason}\n"

    hints =
      for {namespace, count} <- result.hints,
          do:
            "  #{namespace} has no module in this project (skip it when a dependency defines it); `defmodule #{namespace}, do: use(Boundary, #{@opt_out})` would replace #{count} opt-outs\n"

    remaining = for {module, file} <- result.remaining, do: "  #{file}  #{module}\n"

    Enum.join([
      section(if(result.dry_run, do: "plan (dry run):\n", else: "adopted:\n"), mix_exs ++ edits),
      section("not placed:\n", unplaced),
      section("could share a root:\n", hints),
      if(result.dry_run,
        do: "",
        else: section("still in no boundary:\n", remaining, "every module is in a boundary\n")
      )
    ])
  end

  defp section(title, lines, empty \\ "")
  defp section(_title, [], empty), do: empty
  defp section(title, lines, _empty), do: title <> Enum.join(lines)

  defp describe_edit(%{kind: :task, target: target}), do: "classify_to #{target}"

  defp describe_edit(%{kind: :root, covers: covers, wrap: wrap}),
    do: "root (covers #{covers})#{via(wrap)}"

  defp describe_edit(%{kind: :stray, wrap: wrap}), do: "stray#{via(wrap)}"

  defp via(nil), do: ""
  defp via(%{wrapper: wrapper}), do: " via #{wrapper}"
end
