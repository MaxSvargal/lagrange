defmodule Gatehouse.SourceRules.DbInLoop do
  @moduledoc """
  Database work done in Elixir (`testing/FR-12194`): `db_in_loop` names a
  database call inside an `Enum` callback or a `for` body, `filter_after_read`
  an `Enum` filter, count or sum over a variable bound from a read in the same
  function. A database call is an `Ash` read or write, a `Repo` call, a call
  to a module of `source_rules: [db_in_loop: [modules:]]`, or a call to a
  function of the same file that makes one.

  A file in the rule's `seams:` row is permitted with its reason. The
  `db_in_loop: [baseline:]` file counts a file's existing hits in
  `<rule>\\t<path>\\t<count>` rows: a file over its row, or with no row, is
  refused; a row above its count asks to be lowered.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @ash ~w(read read! read_one read_one! get get! load load! calculate calculate!
          count count! exists? aggregate create create! update update! destroy destroy!)a
  @repo_reads_nothing [
    :config,
    :in_transaction?,
    :__adapter__,
    :get_dynamic_repo,
    :put_dynamic_repo
  ]
  @loops ~w(map each reduce reduce_while map_reduce flat_map filter reject find any? all?
            group_by sort_by uniq_by)a
  @in_memory ~w(filter reject find sum sum_by reduce count group_by frequencies_by
                max_by min_by)a

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    own = Keyword.get(config, :db_in_loop, [])
    modules = Keyword.get(own, :modules, [])

    [
      {"db_in_loop", &in_loop(&1, modules),
       "calls the database once per item; read or write them all in one query or bulk action"},
      {"filter_after_read", &after_read(&1, modules),
       "filters, counts or sums rows read from the database in Elixir; " <>
         "put it in the query: a filter, an aggregate or a calculation"}
    ]
    |> Enum.map(fn {name, matcher, fix} ->
      rule(name, &counted(&1, name, {matcher, modules}, fix, config, own[:baseline]))
    end)
  end

  @doc "The lines of `source` that call the database inside a loop; `modules` as in `rules/1`."
  def in_loop(source, modules \\ []), do: scan(source, modules, &loop_hits/2)

  @doc "The lines of `source` that work in Elixir on rows read in the same function."
  def after_read(source, modules \\ []), do: scan(source, modules, &read_hits/2)

  defp scan(source, modules, hits) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, quoted} ->
        modules = Enum.map(modules, &parts/1)
        db = {modules, local_db(quoted, modules)}
        quoted |> defs() |> Enum.flat_map(&hits.(&1, db)) |> Enum.uniq() |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  defp defs(quoted) do
    {_, found} =
      Macro.prewalk(quoted, [], fn
        {kind, _, [_head, [{:do, body} | _]]} = node, acc when kind in [:def, :defp] ->
          {node, [body | acc]}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp local_db(quoted, modules) do
    for {kind, _, [head, [{:do, body} | _]]} <- all(quoted),
        kind in [:def, :defp],
        calls?(body, {modules, MapSet.new()}),
        into: MapSet.new(),
        do: name(head)
  end

  defp name({:when, _, [head | _]}), do: name(head)
  defp name({name, _, _}), do: name

  defp all(quoted) do
    {_, nodes} = Macro.prewalk(quoted, [], &{&1, [&1 | &2]})
    nodes
  end

  defp loop_hits(body, db) do
    for node <- all(body),
        inner <- callbacks(node),
        call <- all(inner),
        db?(call, db),
        do: line(call)
  end

  defp callbacks({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, args}) when fun in @loops,
    do: Enum.filter(args, &match?({kind, _, _} when kind in [:fn, :&], &1))

  defp callbacks({:for, _, args}) when is_list(args) do
    case List.last(args) do
      opts when is_list(opts) -> [Keyword.get(opts, :do)]
      _ -> []
    end
  end

  defp callbacks(_node), do: []

  defp read_hits(body, db) do
    nodes = all(body)

    rows =
      for {op, _, [lhs, rhs]} <- nodes, op in [:=, :<-], read?(rhs, db), v <- vars(lhs), do: v

    for node <- nodes, in_memory?(node, rows), do: line(node)
  end

  defp read?({:|>, _, [_, rhs]}, db), do: read?(rhs, db)
  defp read?(node, db), do: db?(node, db)

  defp vars(pattern) do
    for {name, _, ctx} <- all(pattern), is_atom(name), is_atom(ctx), name != :_, do: name
  end

  defp in_memory?({:|>, _, [lhs, rhs]}, rows), do: in_memory_call?(rhs) and from?(lhs, rows)

  defp in_memory?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, [first | _]}, rows)
       when fun in @in_memory,
       do: from?(first, rows)

  defp in_memory?(_node, _rows), do: false

  defp in_memory_call?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, _}), do: fun in @in_memory
  defp in_memory_call?(_node), do: false

  defp from?({:|>, _, [lhs, _]}, rows), do: from?(lhs, rows)
  defp from?({name, _, ctx}, rows) when is_atom(name) and is_atom(ctx), do: name in rows
  defp from?(_node, _rows), do: false

  defp calls?(body, db), do: Enum.any?(all(body), &db?(&1, db))

  defp db?({{:., _, [{:__aliases__, _, [:Ash]}, fun]}, _, _}, _db), do: fun in @ash

  defp db?({{:., _, [{:__aliases__, _, parts}, fun]}, _, _}, {modules, _})
       when is_atom(fun) and fun not in @repo_reads_nothing do
    List.last(parts) == :Repo or Enum.any?(modules, &(Enum.take(&1, -length(parts)) == parts))
  end

  defp db?({:/, _, [{name, _, ctx}, n]}, {_, locals})
       when is_atom(name) and is_atom(ctx) and is_integer(n),
       do: name in locals

  defp db?({name, _, args}, {_, locals}) when is_atom(name) and is_list(args),
    do: name in locals

  defp db?(_node, _db), do: false

  defp line({_, meta, _}) when is_list(meta), do: meta[:line]

  defp parts(module) when is_atom(module),
    do: module |> Module.split() |> Enum.map(&String.to_atom/1)

  defp parts(module) when is_binary(module),
    do: module |> String.split(".") |> Enum.map(&String.to_atom/1)

  defp counted(root, name, {matcher, modules}, fix, config, baseline) do
    seam = Map.new(seam(config, name))
    rows = rows(root, baseline, name)

    hits =
      for rel <- files(root, Keyword.get(config, :lib, [])),
          lines = lines(root, rel, {name, modules}, matcher),
          lines != [],
          into: %{},
          do: {rel, lines}

    stale =
      for rel <- Enum.uniq(Map.keys(seam) ++ Map.keys(rows)),
          not is_map_key(hits, rel),
          do: %{
            file: rel,
            line: nil,
            message: "permitted or counted, but no longer matches; drop it"
          }

    stale ++
      for {rel, lines} <- hits,
          not is_map_key(seam, rel),
          f <- check(rel, lines, rows[rel], fix),
          do: f
  end

  defp check(rel, lines, nil, fix), do: for(l <- lines, do: %{file: rel, line: l, message: fix})
  defp check(_rel, lines, row, _fix) when row == length(lines), do: []

  defp check(rel, lines, row, fix) when row < length(lines),
    do:
      for(
        l <- lines,
        do: %{file: rel, line: l, message: "over its baseline row of #{row}; #{fix}"}
      )

  defp check(rel, lines, row, _fix),
    do: [
      %{
        file: rel,
        line: nil,
        message: "baseline row #{row} is above its #{length(lines)} hits; lower it"
      }
    ]

  defp rows(_root, nil, _name), do: %{}

  defp rows(root, baseline, name) do
    case File.read(Path.join(root, baseline)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            [^name, rel, count | _] <- [
              line |> String.replace(~r/\s*#.*/, "") |> String.split("\t")
            ],
            {n, ""} <- [Integer.parse(count)],
            into: %{},
            do: {rel, n}

      {:error, _} ->
        %{}
    end
  end
end
