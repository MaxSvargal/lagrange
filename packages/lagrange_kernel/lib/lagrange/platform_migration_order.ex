defmodule Lagrange.Platform.MigrationOrder do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Orders what `ash.codegen` generates so that it runs (`platform/FR-330`): a
  table's columns, then its keys, then the foreign keys that point at them,
  over the migrations of one run. A composite foreign key needs a unique key
  over the columns it points at.
  """
  @moduledoc tier: :internal

  @creates [:create, :create_if_not_exists]
  @drops [:drop, :drop_if_exists]
  @indexes [:index, :unique_index]

  defguardp is_name(name) when is_atom(name) or is_binary(name)

  @doc """
  The order faults of `sources`, `{path, source}` in the order they run, as
  `{path, text}`: a composite foreign key before the key it points at, and an
  index created a second time.
  """
  @spec faults([{Path.t(), String.t()}]) :: [{Path.t(), String.t()}]
  def faults(sources) do
    statements =
      for {path, source} <- sources,
          {_lines, up, _down} <- [parse(source)],
          statement <- up,
          do: Map.put(statement, :path, path)

    late(statements) ++ repeated(statements)
  end

  @doc "Rewrites the generated migrations at `paths` where they hold an order fault."
  @spec fix([Path.t()]) :: :ok
  def fix(paths) do
    paths = Enum.sort(paths)
    sources = for path <- paths, do: {path, File.read!(path)}

    {concurrent, plain} = Enum.split_with(sources, &concurrent?/1)

    # A first run writes the extensions before the tables, so the tables are in the last one.
    if plain != [] and faults(sources) != [] do
      {main, source} = List.last(plain)
      created = created(statements(source))

      keys =
        for file <- concurrent, key <- statements(elem(file, 1)), key.table in created, do: key

      write(main, order(source, keys, created))
      rest = for file <- concurrent, left = without(file, created), do: left
      keys_first(main, rest)
    end

    :ok
  end

  defp concurrent?({_path, source}), do: source =~ ~r/^\s*@disable_ddl_transaction true/m

  defp statements(source) do
    {_lines, up, _down} = parse(source)
    up
  end

  # Faults

  defp late(statements) do
    created = created(statements)

    for {statement, at} <- Enum.with_index(statements),
        {table, columns, name} <- statement.references,
        {before, rest} = Enum.split(statements, at),
        not Enum.any?(before, &(&1.opaque or key?(&1, table, columns))),
        table in created or Enum.any?(rest, &key?(&1, table, columns)) do
      {statement.path,
       "foreign key `#{name}` comes before the unique key " <>
         "(#{Enum.join(columns, ", ")}) of `#{table}` it points at"}
    end
  end

  defp repeated(statements) do
    {faults, _names} =
      Enum.flat_map_reduce(statements, MapSet.new(), fn
        %{index: nil} = statement, names ->
          {[], MapSet.difference(names, MapSet.new(statement.dropped))}

        %{index: %{name: name}} = statement, names ->
          fault = {statement.path, "index `#{name}` is created a second time"}

          {if(statement.guarded or name not in names, do: [], else: [fault]),
           MapSet.put(names, name)}
      end)

    faults
  end

  defp key?(%{primary: columns, table: table, creates: true}, table, columns), do: true

  defp key?(%{index: %{unique: true, columns: columns}, table: table}, table, columns), do: true
  defp key?(_statement, _table, _columns), do: false

  defp created(statements), do: for(%{creates: true, table: table} <- statements, do: table)

  # The order

  defp order(source, keys, created) do
    {lines, up, down} = parse(source)

    up =
      keys
      |> Enum.uniq_by(& &1.index.name)
      |> Enum.reject(fn key -> Enum.any?(up, &(&1.index && &1.index.name == key.index.name)) end)
      |> Enum.reduce(fold(up, created), &place/2)

    lines |> replace(down, reverse(down)) |> replace(statements(source), sort(up, created))
  end

  # Columns a later `alter` adds to a table the migration creates come with it.
  defp fold(statements, created) do
    {adds, rest} =
      Enum.split_with(statements, fn statement ->
        statement.adds != [] and not statement.creates and statement.only_adds and
          statement.table in created and
          not Enum.any?(statement.targets, &(&1 in created))
      end)

    Enum.map(rest, fn
      %{creates: true} = create ->
        adds |> Enum.filter(&(&1.table == create.table)) |> Enum.reduce(create, &merge/2)

      statement ->
        statement
    end)
  end

  defp merge(add, create) do
    {body, [last]} = create.text |> String.split("\n") |> Enum.split(-1)
    added = add.text |> String.split("\n") |> Enum.slice(add.body..-2//1)

    %{
      create
      | text: Enum.join(body ++ [""] ++ added ++ [last], "\n"),
        adds: create.adds ++ add.adds,
        targets: create.targets ++ add.targets,
        references: create.references ++ add.references
    }
  end

  defp place(key, statements) do
    key = %{key | text: String.replace(key.text, ~r/,\s*concurrently: true/, "")}

    last =
      statements
      |> Enum.with_index()
      |> Enum.filter(fn {statement, _at} -> adds?(statement, key.table, key.index.columns) end)
      |> List.last()

    case last do
      {_statement, at} -> List.insert_at(statements, at + 1, key)
      nil -> statements ++ [key]
    end
  end

  defp adds?(statement, table, columns),
    do:
      statement.table == table and
        (statement.creates or Enum.any?(columns, &(&1 in statement.adds)))

  # Each statement keeps its place unless one it needs comes later.
  defp sort(statements, created) do
    numbered = Enum.with_index(statements)

    needs =
      Map.new(numbered, fn {statement, at} -> {at, needs(statement, at, numbered, created)} end)

    emit(numbered, needs, [])
  end

  defp emit([], _needs, done), do: done |> Enum.reverse() |> Enum.map(&elem(&1, 0))

  defp emit(left, needs, done) do
    waiting = MapSet.new(left, &elem(&1, 1))
    next = Enum.find(left, hd(left), fn {_, at} -> MapSet.disjoint?(needs[at], waiting) end)
    emit(List.delete(left, next), needs, [next | done])
  end

  defp needs(statement, at, numbered, created) do
    for {other, i} <- numbered,
        i != at,
        needs?(statement, other) or pointed_at?(statement, other, created) or
          (i < at and other.adds != [] and
             (other.table == statement.table or named?(statement, other))),
        into: MapSet.new(),
        do: i
  end

  defp needs?(%{creates: true}, _other), do: false
  defp needs?(statement, other), do: adds?(other, statement.table, statement.columns)

  defp pointed_at?(statement, other, created) do
    (other.creates and other.table in statement.targets and other.table != statement.table) or
      Enum.any?(statement.references, fn {table, columns, _name} ->
        table in created and table != statement.table and
          (key?(other, table, columns) or adds?(other, table, columns))
      end)
  end

  defp named?(%{table: nil, text: text}, %{table: table}),
    do: text =~ ~r/\b#{Regex.escape(table)}\b/

  defp named?(_statement, _other), do: false

  # The rollback drops the foreign keys first, and no column of a table it drops.
  defp reverse(down) do
    dropped = for %{drops: table} when table != nil <- down, do: table

    {constraints, rest} = Enum.split_with(down, & &1.constraint)
    constraints ++ Enum.reject(rest, &(&1.only_removes and &1.table in dropped))
  end

  # The files

  defp without({path, source}, created) do
    {lines, up, down} = parse(source)

    case Enum.reject(up, &(&1.table in created)) do
      [] ->
        File.rm!(path)
        nil

      left ->
        lines = replace(lines, down, Enum.reject(down, &(&1.table in created)))
        write(path, replace(lines, up, left))
        path
    end
  end

  # A key of a table that was there before builds concurrently, in a migration
  # of its own, which runs first when the main one points at the key.
  defp keys_first(main, [keys | _]) do
    source = File.read!(main)
    built = keys |> File.read!() |> statements()

    points? =
      for %{references: references} <- statements(source),
          {table, columns, _name} <- references,
          Enum.any?(built, &key?(&1, table, columns)),
          do: true

    ready? =
      not Enum.any?(statements(source), fn statement ->
        Enum.any?(built, &(statement.adds != [] and adds?(statement, &1.table, &1.index.columns)))
      end)

    if points? != [] and ready?, do: swap(main, keys)
  end

  defp keys_first(_main, []), do: :ok

  defp swap(first, second) do
    [{one, name}, {two, other}] =
      for path <- [first, second],
          [version, name] = path |> Path.basename() |> String.split("_", parts: 2),
          do: {version, name}

    dir = Path.dirname(first)
    File.rename!(second, Path.join(dir, "#{one}_#{other}"))
    File.rename!(first, Path.join(dir, "#{two}_#{name}"))
  end

  defp write(path, source) do
    {format, _opts} = Mix.Tasks.Format.formatter_for_file(path)
    File.write!(path, format.(source))
  end

  # The source: `{lines, up, down}`, each body the list of its statements with
  # the lines they and the comments before them take.

  defp parse(source) do
    lines = String.split(source, "\n")

    case Code.string_to_quoted(source, token_metadata: true) do
      {:ok, ast} ->
        up = body(ast, :up, lines)
        {lines, if(up == [], do: body(ast, :change, lines), else: up), body(ast, :down, lines)}

      {:error, _unreadable} ->
        {lines, [], []}
    end
  end

  defp body(ast, name, lines) do
    ast
    |> Macro.prewalker()
    |> Enum.find_value([], fn
      {:def, meta, [{^name, _, args}, [{_do, block}]]} when args in [nil, []] ->
        nodes = with {:__block__, _, nodes} <- block, do: nodes
        nodes |> List.wrap() |> spans(first_line(meta), lines)

      _node ->
        nil
    end)
  end

  defp spans(nodes, from, lines) do
    {statements, _from} =
      Enum.map_reduce(nodes, from, fn node, from ->
        to = last_line(node)
        text = lines |> Enum.slice((from - 1)..(to - 1)//1) |> Enum.join("\n")
        {node |> read(from) |> Map.merge(%{from: from, to: to, text: text}), to + 1}
      end)

    statements
  end

  # A `do:` body starts on the line of its call.
  defp first_line(meta), do: if(meta[:do], do: meta[:do][:line] + 1, else: meta[:line])

  defp last_line(node) do
    node
    |> Macro.prewalker()
    |> Enum.flat_map(fn
      {_, meta, _} when is_list(meta) ->
        for at <- [meta, meta[:closing], meta[:end], meta[:end_of_expression]],
            line = at[:line],
            do: line

      _leaf ->
        []
    end)
    |> Enum.max(fn -> 1 end)
  end

  # `new` in the lines `old` took, which follow each other.
  defp replace(source, old, new) when is_binary(source),
    do: source |> String.split("\n") |> replace(old, new)

  defp replace(lines, [], _new), do: Enum.join(lines, "\n")

  defp replace(lines, [first | _] = old, new) do
    {before, rest} = Enum.split(lines, first.from - 1)
    rest = Enum.drop(rest, List.last(old).to - first.from + 1)
    Enum.join(before ++ Enum.map(new, &("\n" <> String.trim(&1.text, "\n"))) ++ rest, "\n")
  end

  @blank %{
    table: nil,
    creates: false,
    guarded: false,
    adds: [],
    only_adds: false,
    only_removes: false,
    primary: nil,
    columns: [],
    targets: [],
    references: [],
    index: nil,
    constraint: false,
    drops: nil,
    dropped: [],
    opaque: false,
    body: nil
  }

  defp read({verb, meta, [{:table, _, [table | _]}, [{_do, block}]]}, from)
       when verb in [:alter | @creates] and is_name(table) do
    entries = with {:__block__, _, entries} <- block, do: entries
    entries = List.wrap(entries)
    adds = for {:add, _, [column | _]} <- entries, do: name(column)

    primary =
      for {:add, _, [column | _] = args} <- entries, options(args)[:primary_key], do: name(column)

    references =
      for {_, _, [column, {:references, _, [target | _] = args} | _]} <- entries,
          options = options(args),
          do: {name(column), name(target), options}

    composite =
      for {column, target, options} <- references,
          Keyword.keyword?(options[:with]),
          do: {column, target, options}

    %{
      @blank
      | table: to_string(table),
        creates: verb != :alter,
        adds: adds,
        only_adds: Enum.all?(entries, &match?({:add, _, _}, &1)),
        only_removes: verb == :alter and Enum.all?(entries, &match?({:remove, _, _}, &1)),
        primary: columns(primary),
        columns:
          for(
            {column, _, options} <- composite,
            name <- [column | names(Keyword.keys(options[:with]))],
            do: name
          ),
        targets: for({_, target, _} <- references, do: target),
        references:
          for {column, target, options} <- composite do
            pointed = [options[:column] || :id | Keyword.values(options[:with])]
            {target, columns(pointed), name(options[:name] || "#{table}_#{column}_fkey")}
          end,
        body: first_line(meta) - from
    }
  end

  defp read({verb, _, [{:table, _, [table | _]}]}, _from)
       when verb in @creates and is_name(table),
       do: %{@blank | table: to_string(table), creates: true}

  defp read({verb, _, [{index, _, [table, columns | _] = args}]}, _from)
       when verb in @creates and index in @indexes and is_name(table) and is_list(columns) do
    options = options(args)

    %{
      @blank
      | table: to_string(table),
        guarded: verb == :create_if_not_exists,
        columns: names(columns),
        index: %{
          name: index_name(table, columns, options),
          columns: columns(columns),
          unique: (index == :unique_index or options[:unique] == true) and options[:where] == nil
        }
    }
  end

  defp read({verb, _, [{:table, _, [table | _]} | _]}, _from)
       when verb in @drops and is_name(table),
       do: %{@blank | table: to_string(table), drops: to_string(table)}

  defp read({verb, _, [{:constraint, _, [table | _]} | _]}, _from)
       when verb in @drops and is_name(table),
       do: %{@blank | table: to_string(table), constraint: true}

  defp read({verb, _, [{index, _, [table, columns | _] = args} | _]}, _from)
       when verb in @drops and index in @indexes and is_name(table) and is_list(columns),
       do: %{
         @blank
         | table: to_string(table),
           dropped: [index_name(table, columns, options(args))]
       }

  defp read({verb, _, [{:constraint, _, [table | _]} | _]}, _from)
       when verb in @creates and is_name(table),
       do: %{@blank | table: to_string(table)}

  defp read({:execute, _, [sql | _]}, _from) when is_binary(sql),
    do: %{@blank | opaque: sql =~ ~r/unique|primary key/i}

  defp read(_node, _from), do: %{@blank | opaque: true}

  defp options(args) do
    case List.last(args) do
      [{key, _} | _] = options when is_atom(key) -> options
      _none -> []
    end
  end

  defp index_name(table, columns, options),
    do: name(options[:name] || Enum.join([table | names(columns)] ++ ["index"], "_"))

  defp columns(list), do: list |> names() |> Enum.sort()

  defp names(list), do: Enum.map(list, &name/1)

  defp name(name) when is_name(name), do: to_string(name)
  defp name(node), do: Macro.to_string(node)
end
