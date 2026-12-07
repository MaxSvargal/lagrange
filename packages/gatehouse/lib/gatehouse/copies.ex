defmodule Gatehouse.Copies do
  @moduledoc """
  The copies check (`platform/FR-264`): a product module that re-implements
  a public or extension module of a platform package, by its public
  functions (behaviour callbacks are not among them) or by the fingerprints
  of its function bodies; a product module
  under a namespace a platform package owns; and a product file that
  replaces a platform `priv/` file. A module that names the platform module
  or implements it as a behaviour is a caller or a contributor, never a
  copy. A known copy passes as a row of `copies.exemptions` the base holds,
  until its end date.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Bookkeeping, Finding}
  alias Gatehouse.Graph.{References, Surface}

  @catalog "mix gatehouse.tier --points"
  @exemptions "copies.exemptions"
  @least 3
  @supervised [start_link: 0, start_link: 1, child_spec: 1]
  @published [:public, :extension]
  @live_view [
    mount: 3,
    render: 1,
    handle_params: 3,
    handle_event: 3,
    handle_info: 2,
    handle_call: 3,
    handle_cast: 2,
    handle_async: 3,
    terminate: 2
  ]
  @live_component [
    mount: 1,
    update: 2,
    update_many: 1,
    render: 1,
    handle_event: 3,
    handle_async: 3
  ]
  @gen_server [
    init: 1,
    handle_call: 3,
    handle_cast: 2,
    handle_info: 2,
    handle_continue: 2,
    terminate: 2,
    code_change: 3,
    format_status: 1,
    format_status: 2
  ]

  @type unit :: %{
          module: module(),
          file: String.t(),
          public: MapSet.t({atom(), arity()}),
          prints: MapSet.t(integer()),
          names: MapSet.t(module()),
          behaviours: [module()]
        }

  @doc """
  The findings of the product at `root` against the platform `packages`
  (default: every resolved dependency holding an `api.snapshot`), after its
  exemption rows. `today:` dates the rows.
  """
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts \\ []) do
    packages = Keyword.get_lazy(opts, :packages, &Surface.packages/0)
    copies = copies(root, packages)

    exemption_findings(
      copies,
      read(Path.join(root, @exemptions)),
      Keyword.get_lazy(opts, :base, fn -> at_base(root) end),
      Keyword.get_lazy(opts, :today, &Date.utc_today/0)
    )
  end

  @doc "Every copy, squat and replaced file of the product at `root`, before exemptions."
  @spec copies(Path.t(), [Path.t()]) :: [Finding.t()]
  def copies(root, packages) do
    platform = platform(packages)
    product = product(root, packages)

    (bodies(product, platform) ++ squats(product, platform) ++ replaced(root, packages))
    |> Enum.uniq_by(&{&1.file, &1.message})
  end

  defp platform(packages) do
    for package <- packages,
        rel <- Gatehouse.SourceRules.listed(package, "{lib,test_kit}/**/*.ex", excluded: true),
        path = Path.join(package, rel),
        tiers = References.tiers(path),
        unit <- units(path, Path.relative_to(path, package)),
        do: Map.put(unit, :tier, tiers[unit.module])
  end

  defp product(root, packages) do
    inside = Enum.map(packages, &Path.expand/1)

    for rel <-
          Gatehouse.SourceRules.listed(
            root,
            ["lib/**/*.ex", Path.join(["apps", "*", "lib/**/*.ex"])],
            excluded: true
          ),
        path = Path.join(root, rel),
        not Enum.any?(inside, &String.starts_with?(Path.expand(path), &1 <> "/")),
        unit <- units(path, Path.relative_to(path, root)),
        do: unit
  end

  defp bodies(product, platform) do
    published = Enum.filter(platform, &(&1.tier in @published))

    for unit <- product,
        MapSet.size(unit.public) >= @least,
        original <- published,
        not calls?(unit, original.module),
        reason = likeness(unit, original) do
      %Finding{
        rule: "copies",
        file: unit.file,
        message:
          "#{inspect(unit.module)} copies #{inspect(original.module)} (#{reason}); " <>
            "contribute to its extension point instead, listed by `#{@catalog}`"
      }
    end
  end

  defp calls?(unit, module),
    do: MapSet.member?(unit.names, module) or module in unit.behaviours

  defp likeness(unit, original) do
    cond do
      half?(unit.public, original.public) -> "public functions"
      half?(unit.prints, original.prints) -> "function bodies"
      true -> nil
    end
  end

  defp half?(ours, theirs) do
    shared = ours |> MapSet.intersection(theirs) |> MapSet.size()
    shared >= @least and shared * 2 >= MapSet.size(theirs)
  end

  defp squats(product, platform) do
    modules = platform |> Enum.map(& &1.module) |> Enum.uniq()
    roots = Surface.namespaces(modules)

    for unit <- product, namespace = namespace(unit.module, modules, roots) do
      %Finding{
        rule: "copies",
        file: unit.file,
        message:
          "#{inspect(unit.module)} sits under the platform namespace #{inspect(namespace)}; " <>
            "name it under the product's own namespace and contribute to the platform " <>
            "through an extension point, listed by `#{@catalog}`"
      }
    end
  end

  defp namespace(module, modules, roots) do
    name = inspect(module)

    owner =
      modules
      |> Enum.filter(&(name == inspect(&1) or String.starts_with?(name, inspect(&1) <> ".")))
      |> Enum.max_by(&String.length(inspect(&1)), fn -> nil end)

    owner || Enum.find(roots, &(inspect(&1) == hd(Module.split(module))))
  end

  defp replaced(root, packages) do
    inside = Enum.map(packages, &(real(&1) <> "/"))

    for package <- packages,
        priv = Path.join(package, "priv"),
        rel <- Gatehouse.SourceRules.listed(priv, "**", excluded: true),
        path = Path.join(priv, rel),
        File.regular?(path),
        candidate <- [rel, Path.join("priv", rel)],
        File.regular?(Path.join(root, candidate)),
        resolved = real(Path.join(root, candidate)),
        not Enum.any?(inside, &String.starts_with?(resolved, &1)),
        same?(path, Path.join(root, candidate)) do
      %Finding{
        rule: "copies",
        file: candidate,
        message:
          "#{candidate} replaces #{Path.basename(package)}'s priv/#{rel}; " <>
            "contribute through an extension point instead, listed by `#{@catalog}`"
      }
    end
  end

  defp real(path, hops \\ 0) do
    parts = path |> Path.expand() |> Path.split()

    Enum.find_value(1..(length(parts) - 1)//1, Path.join(parts), fn index ->
      link = Path.join(Enum.take(parts, index + 1))

      case File.read_link(link) do
        {:ok, target} when hops < 40 ->
          real(
            Path.join([Path.expand(target, Path.dirname(link)) | Enum.drop(parts, index + 1)]),
            hops + 1
          )

        _other ->
          nil
      end
    end)
  end

  defp same?(platform, product) do
    ours = File.read!(product)
    theirs = File.read!(platform)
    ours == theirs or (Path.extname(product) == ".md" and heading(ours) == heading(theirs))
  end

  defp heading(text) do
    case Regex.run(~r/^#+\s+(.+)$/m, text) do
      [_, title] -> String.trim(title)
      nil -> make_ref()
    end
  end

  @doc "The modules `path` defines, with their public functions, body fingerprints and the modules they name."
  @spec units(Path.t(), String.t()) :: [unit()]
  def units(path, file) do
    case path |> File.read!() |> Code.string_to_quoted() do
      {:ok, ast} -> modules(ast, [], file)
      {:error, _} -> []
    end
  end

  defp modules({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix, file)
       when is_list(parts) do
    name = prefix ++ Enum.map(parts, &Atom.to_string/1)
    module = Module.concat(name)
    statements = statements(body)
    aliases = aliases(statements, module)

    defs =
      for {kind, _, [head | rest]} <- statements,
          kind in [:def, :defmacro],
          {fun, args, guards} <- [head(head)],
          is_atom(fun) and not is_nil(fun),
          do: {fun, args, guards, rest}

    callbacks = callbacks(statements, aliases, module)
    otp = if(uses_gen_server?(statements, aliases, module), do: @gen_server, else: [])

    unit = %{
      module: module,
      file: file,
      public:
        for(
          {fun, args, _, _} <- defs,
          not MapSet.member?(callbacks, {fun, length(args)}),
          {fun, length(args)} not in @supervised,
          into: MapSet.new(),
          do: {fun, length(args)}
        ),
      prints:
        for(
          {fun, args, guards, rest} <- defs,
          {fun, length(args)} not in @supervised,
          {fun, length(args)} not in otp,
          clause = {args, guards, rest},
          into: MapSet.new(),
          do: print(clause, aliases)
        ),
      names: names(statements, aliases, module),
      behaviours:
        for(
          {:@, _, [{:behaviour, _, [ref]}]} <- statements,
          is_tuple(ref),
          do: expand(ref, aliases, module)
        )
    }

    [unit | Enum.flat_map(statements, &modules(&1, name, file))]
  end

  defp modules({:__block__, _, list}, prefix, file),
    do: Enum.flat_map(list, &modules(&1, prefix, file))

  defp modules(_other, _prefix, _file), do: []

  defp uses_gen_server?(statements, aliases, module) do
    Enum.any?(statements, fn
      {:use, _, [used | _]} -> expand(used, aliases, module) == GenServer
      _statement -> false
    end)
  end

  defp callbacks(statements, aliases, module) do
    {marked, _pending} =
      Enum.reduce(statements, {MapSet.new(), false}, fn
        {:@, _, [{:impl, _, [false]}]}, {acc, _} ->
          {acc, false}

        {:@, _, [{:impl, _, [_]}]}, {acc, _} ->
          {acc, true}

        {kind, _, [head | _]}, {acc, pending} when kind in [:def, :defmacro] ->
          case head(head) do
            {fun, args, _} when pending and is_atom(fun) and not is_nil(fun) ->
              {MapSet.put(acc, {fun, length(args)}), false}

            _other ->
              {acc, pending}
          end

        _statement, state ->
          state
      end)

    for {:use, _, [used | rest]} <- statements,
        callback <- used_callbacks(expand(used, aliases, module), rest),
        into: marked,
        do: callback
  end

  defp used_callbacks(Phoenix.LiveView, _), do: @live_view
  defp used_callbacks(Phoenix.LiveComponent, _), do: @live_component
  defp used_callbacks(GenServer, _), do: @gen_server
  defp used_callbacks(_web, [:live_view | _]), do: @live_view
  defp used_callbacks(_web, [:live_component | _]), do: @live_component
  defp used_callbacks(_other, _), do: []

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]

  defp head({:when, _, [inner | guards]}) do
    {fun, args, _} = head(inner)
    {fun, args, guards}
  end

  defp head({fun, _, args}) when is_atom(fun), do: {fun, List.wrap(args), []}
  defp head(_other), do: {nil, [], []}

  defp aliases(statements, module) do
    for {:alias, _, [{:__aliases__, _, parts} | rest]} <- statements,
        is_list(parts),
        reduce: %{} do
      acc ->
        full = expand_parts(parts, acc, module)

        case rest do
          [[as: {:__aliases__, _, [as]}]] -> Map.put(acc, as, full)
          _ -> Map.put(acc, List.last(full), full)
        end
    end
  end

  defp expand({:__aliases__, _, parts}, aliases, module) when is_list(parts) do
    full = expand_parts(parts, aliases, module)
    if Enum.all?(full, &is_atom/1), do: Module.concat(full), else: nil
  end

  defp expand(other, _aliases, _module), do: other

  defp expand_parts([{:__MODULE__, _, _} | rest], _aliases, module) when not is_nil(module),
    do: Module.split(module) |> Enum.map(&String.to_atom/1) |> Kernel.++(rest)

  defp expand_parts([first | rest], aliases, _module) when is_atom(first),
    do: Map.get(aliases, first, [first]) ++ rest

  defp expand_parts(parts, _aliases, _module), do: parts

  defp names(statements, aliases, module) do
    {_, found} =
      Macro.prewalk(statements, MapSet.new(), fn
        {:__aliases__, _, parts} = node, acc when is_list(parts) ->
          full = expand_parts(parts, aliases, module)

          {node,
           if(Enum.all?(full, &is_atom/1), do: MapSet.put(acc, Module.concat(full)), else: acc)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  @doc """
  The fingerprint of one function clause: its arguments, guards and body
  with metadata dropped, aliases expanded, `__MODULE__` made neutral and
  each variable renamed by the position it first appears in.
  """
  @spec print(Macro.t(), map()) :: integer()
  def print(clause, aliases) do
    {normal, _} =
      Macro.prewalk(clause, %{}, fn
        {:__MODULE__, _, ctx}, vars when is_atom(ctx) ->
          {:__module__, vars}

        {:__aliases__, _, parts}, vars when is_list(parts) ->
          {{:alias, expand_parts(parts, aliases, nil)}, vars}

        {name, _, ctx}, vars when is_atom(name) and is_atom(ctx) ->
          if String.starts_with?(Atom.to_string(name), "_") do
            {:_, vars}
          else
            index = Map.get(vars, name, map_size(vars))
            {{:var, index}, Map.put_new(vars, name, index)}
          end

        {form, meta, args}, vars when is_list(meta) ->
          {{form, [], args}, vars}

        other, vars ->
          {other, vars}
      end)

    :erlang.phash2(normal)
  end

  @doc """
  The findings left after the exemption `rows`: a copy a row names passes
  until the row's `until:` date; a row past that date, a row whose copy is
  gone, a row lacking its reason, owner, date or follow-up, and a row the
  `base` rows do not hold (`:all` when this tree is the base) each fail.
  """
  @spec exemption_findings(
          [Finding.t()],
          [Bookkeeping.row()],
          [Bookkeeping.row()] | :all,
          Date.t()
        ) ::
          [Finding.t()]
  def exemption_findings(copies, rows, base, today) do
    held = if base == :all, do: :all, else: MapSet.new(base, & &1.key)

    open =
      Enum.reject(copies, fn finding ->
        Enum.any?(rows, &(names?(finding, &1) and live?(&1, today)))
      end)

    open ++ Enum.flat_map(rows, &row_findings(&1, copies, held, today))
  end

  defp row_findings(row, copies, held, today) do
    problems =
      [
        incomplete(row),
        if(held != :all and not MapSet.member?(held, row.key),
          do:
            "the base does not hold this row: a new copy cannot be exempted on the branch " <>
              "that adds it; add an extension point instead"
        ),
        if(not live?(row, today) and complete?(row),
          do: "its end date #{row.until} has passed; land its follow-up #{row.change}"
        ),
        if(not Enum.any?(copies, &names?(&1, row)),
          do: "its copy is gone; delete the row"
        )
      ]
      |> Enum.reject(&is_nil/1)

    for problem <- problems do
      %Finding{rule: "copies", file: @exemptions, message: "row #{row.key}: #{problem}"}
    end
  end

  defp incomplete(row) do
    missing =
      for {field, value} <- [
            reason: row.values,
            owner: row.owner,
            until: row.until,
            change: row.change
          ],
          value in [nil, []],
          do: field

    if missing != [],
      do: "lacks #{Enum.map_join(missing, ", ", &"`#{&1}`")}"
  end

  defp complete?(row), do: is_nil(incomplete(row))

  defp live?(row, today) do
    case row.until && Date.from_iso8601(row.until) do
      {:ok, until} -> Date.compare(today, until) != :gt
      _ -> false
    end
  end

  defp names?(finding, row) do
    String.starts_with?(finding.message, row.key <> " ") or finding.file == row.key
  end

  @doc "The exemption rows of the file at `path`, `[]` when there is none."
  @spec read(Path.t()) :: [Bookkeeping.row()]
  def read(path) do
    case File.read(path) do
      {:ok, text} -> parse(text)
      {:error, _} -> []
    end
  end

  defp parse(text) do
    for line <- String.split(text, "\n"),
        trimmed = String.trim(line),
        trimmed != "" and not String.starts_with?(trimmed, "#"),
        do: Bookkeeping.row(:keyed, line)
  end

  defp at_base(root) do
    ref = Base.ref(root)

    with nil <- Base.skip(root, ref),
         {:ok, fork} <- Base.fork(root, ref) do
      case System.cmd("git", ["show", "#{fork}:./#{@exemptions}"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {text, 0} -> parse(text)
        _absent -> []
      end
    else
      _no_base -> :all
    end
  end

  @doc "Prints the findings of the product at `root` and returns whether there were none."
  @spec main(Path.t()) :: boolean()
  def main(root) do
    case findings(root) do
      [] ->
        true

      found ->
        Enum.each(found, &IO.puts("  #{&1.file}: #{&1.message}"))
        IO.puts("copies (platform/FR-264): #{length(found)} findings")
        false
    end
  end
end
