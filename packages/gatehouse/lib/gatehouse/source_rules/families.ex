defmodule Gatehouse.SourceRules.Families do
  @moduledoc """
  A new module of a family the project declares elsewhere needs a reasoned
  exit, and a family's ceiling only falls. The families are data:

      source_rules: [
        modules: [Gatehouse.SourceRules.Families],
        families: [
          [name: :small_validation, match: {:use, "Ash.Resource.Validation"}, max_lines: 40,
           hint: "a rule of the rules section", ceiling: "ceilings/small_validation.ceiling"]
        ]
      ]

  `match:` is `{:use, M}`, `{:use, M, arg}`, `{:behaviour, M}`, `{:path, glob}`
  or `{:block, name}`, a block inside an `except_block:` one not counted.
  `when: {m, f}` also asks `m.f(module_name, file)`. `in:` holds the globs,
  `lib/**/*.ex` by default. A family with no `match:` only keeps its ceiling,
  a file holding one number, which a person's commit alone raises.

  The exit is read from source: `@moduledoc manual_exit: [family: NAME, reason: "..."]`,
  or `@manual_exit family: NAME, reason: "..."` where the attribute is registered,
  since the compiler warns of an unused one.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [config: 0, files: 2, lines: 4, rule: 2]

  alias Gatehouse.Base

  @keys [
    :name,
    :hint,
    :match,
    :max_lines,
    :except_block,
    :when,
    :ceiling,
    in: ["lib/**/*.ex"]
  ]

  @impl true
  def rules, do: [rule("families", &check/1)]

  defp check(root) do
    families = for f <- config()[:families] || [], do: Keyword.validate!(f, @keys)
    ref = Base.ref(root)
    found = for family <- families, do: {family, members(root, family)}
    new = new(root, ref, for({_, members} <- found, {file, _, _} <- members, do: file))

    Enum.flat_map(found, fn {family, members} ->
      open = for {file, module, :none} <- members, do: {file, module}

      blank =
        for {file, module, :blank} <- members,
            do: finding(file, module, "leaves #{family[:name]} with no reason: give one")

      fresh =
        for {file, module} <- open,
            new.(file, module.name),
            do:
              finding(
                file,
                module,
                "is a new #{family[:name]} module: #{family[:hint]}, or `@moduledoc manual_exit: " <>
                  "[family: #{inspect(family[:name])}, reason: \"...\"]`"
              )

      blank ++ fresh ++ ceiling(root, ref, family, length(open))
    end)
  end

  defp finding(file, module, text),
    do: %{file: file, line: module.line, message: "#{module.name} #{text}"}

  defp members(root, family) do
    for file <- if(family[:match], do: files(root, family[:in]), else: []),
        [first | _] = modules <- [lines(root, file, "families", &modules/1)],
        module <- modules,
        member?(family[:match], module, file, module == first, family),
        module.lines <= (family[:max_lines] || module.lines),
        asked?(family[:when], module.name, file),
        do: {file, module, exit_of(module, family[:name])}
  end

  defp member?({:use, target}, module, _file, _first?, _family),
    do: Enum.any?(module.uses, &(hd(&1) == name(target)))

  defp member?({:use, target, arg}, module, _file, _first?, _family),
    do: [name(target), inspect(arg)] in module.uses

  defp member?({:behaviour, target}, module, _file, _first?, _family),
    do: name(target) in module.behaviours

  defp member?({:path, glob}, _module, file, first?, _family),
    do: first? and file =~ Gatehouse.Glob.to_regex(glob)

  defp member?({:block, block}, module, _file, _first?, family),
    do: Enum.any?(module.blocks, &(hd(&1) == block and family[:except_block] not in tl(&1)))

  defp name(module) when is_atom(module), do: inspect(module)
  defp name(module), do: module

  defp asked?(nil, _name, _file), do: true
  defp asked?({m, f}, name, file), do: apply(m, f, [name, file])

  defp exit_of(module, family) do
    case Enum.find(module.exits, &(&1[:family] == family)) do
      nil -> :none
      row -> if row[:reason] |> to_string() |> String.trim() == "", do: :blank, else: :reason
    end
  end

  # Whether the diff adds a module: no file it changed or deleted held the name at the base.
  defp new(root, ref, files) do
    with nil <- Base.skip(root, ref),
         {:ok, changes} <- Base.changes(root, ref),
         touched = for({_kind, file} <- changes, file in files, into: MapSet.new(), do: file),
         true <- MapSet.size(touched) > 0 do
      held =
        for {kind, file} <- changes,
            kind != :added,
            Path.extname(file) == ".ex",
            {:ok, source} <- [Base.show(root, ref, file)],
            module <- modules(source),
            into: MapSet.new(),
            do: module.name

      &(&1 in touched and &2 not in held)
    else
      _nothing_new -> fn _file, _name -> false end
    end
  end

  defp ceiling(root, ref, family, count) do
    path = family[:ceiling]
    limit = path && number(File.read(Path.join(root, path)))
    base = limit && number(Base.show(root, ref, path))

    for {true, message} <- [
          {path != nil and limit == nil, "holds no number"},
          {limit != nil and count > limit,
           "#{family[:name]} has #{count} modules with no exit, over #{limit}: #{family[:hint]}"},
          {base != nil and limit > base and Base.person_commit(root, ref, path) == nil,
           "rose from #{base} to #{limit}: only a person's commit raises it"}
        ],
        do: %{file: path, line: nil, message: message}
  end

  defp number({:ok, text}) do
    with [digits] <- Regex.run(~r/^\d+/m, text), do: String.to_integer(digits)
  end

  defp number(_missing), do: nil

  defp modules(source) do
    case Code.string_to_quoted(source, token_metadata: true, emit_warnings: false) do
      {:ok, ast} -> modules(ast, "")
      {:error, _} -> []
    end
  end

  defp modules(ast, scope) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:quote, _, _}, acc ->
          {nil, acc}

        {:defmodule, meta, [alias, [do: body]]}, acc ->
          name = scope <> Macro.to_string(alias)
          {nil, acc ++ [facts(name, meta, statements(body)) | modules(body, name <> ".")]}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp facts(name, meta, statements) do
    attributes = for {:@, _, [{key, _, [value]}]} <- statements, do: {key, value}

    %{
      name: name,
      line: meta[:line],
      lines: meta[:end][:line] - meta[:line] + 1,
      uses: for({:use, _, args} <- statements, do: Enum.map(args, &Macro.to_string/1)),
      behaviours: for({:behaviour, target} <- attributes, do: Macro.to_string(target)),
      blocks: blocks(statements, []),
      exits:
        for({:manual_exit, opts} <- attributes, do: opts) ++
          for({:moduledoc, [manual_exit: opts]} <- attributes, do: opts)
    }
  end

  # Each `do` block as its name and the names of the blocks around it, inner first.
  defp blocks(statements, around) do
    for {name, _, [_ | _] = args} when is_atom(name) <- statements,
        [do: body] <- [List.last(args)],
        block <- [[name | around] | blocks(statements(body), [name | around])],
        do: block
  end

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]
end
