defmodule Gatehouse.Graph.Migrations do
  @moduledoc """
  The migration parser: a migration file's definitions and attributes off
  its AST, literals kept with their positions, and the tables a SQL string
  names (`verification/FR-067`).
  """
  @moduledoc tier: :public

  @doc "The top-level expressions, `def`s and attributes of a migration's `text`."
  def parse(text) do
    {:ok, ast} =
      Code.string_to_quoted(text,
        columns: true,
        token_metadata: true,
        literal_encoder: &{:ok, {:__literal__, &2, [&1]}}
      )

    {:defmodule, _, [_alias, [{{:__literal__, _, [:do]}, body}]]} = ast
    top = block(body)

    defs =
      for {kind, meta, [head | _] = args} <- top, kind in [:def, :defp] do
        {name, arity} = head_name(head)
        %{kind: kind, name: name, arity: arity, meta: meta, args: args, body: def_body(args)}
      end

    attributes =
      for {:@, _, [{name, _, [value]}]} <- top, into: %{}, do: {name, value}

    %{top: top, defs: defs, attributes: attributes}
  end

  defp block({:__block__, _, exprs}), do: exprs
  defp block(expr), do: [expr]

  defp head_name({:when, _, [head | _]}), do: head_name(head)
  defp head_name({name, _, args}) when is_list(args), do: {name, length(args)}
  defp head_name({name, _, _}), do: {name, 0}

  defp def_body([_head, [{{:__literal__, _, [:do]}, body} | _]]), do: block(body)
  defp def_body(_), do: []

  @sql [
    ~r/ALTER\s+TABLE\s+(?>(?:IF\s+EXISTS\s+)?)(?:ONLY\s+)?"?(?:public"?\."?)?(\w+)/i,
    ~r/CREATE\s+(?:UNIQUE\s+)?INDEX\s+(?:CONCURRENTLY\s+)?(?>(?:IF\s+NOT\s+EXISTS\s+)?)(?:"?\w+"?\s+)?ON\s+(?:ONLY\s+)?"?(?:public"?\."?)?(\w+)/i,
    ~r/CREATE\s+TABLE\s+(?>(?:IF\s+NOT\s+EXISTS\s+)?)"?(?:public"?\."?)?(\w+)/i,
    ~r/DROP\s+TABLE\s+(?>(?:IF\s+EXISTS\s+)?)"?(?:public"?\."?)?(\w+)/i,
    ~r/(?:CREATE|DROP)\s+(?:OR\s+REPLACE\s+)?TRIGGER\s+(?>(?:IF\s+EXISTS\s+)?)"?\w+"?\s+(?:(?:BEFORE|AFTER|INSTEAD\s+OF)\s+[\w\s,]+?\s+)?ON\s+"?(?:public"?\."?)?(\w+)/i,
    ~r/COMMENT\s+ON\s+(?:TABLE|COLUMN)\s+"?(?:public"?\."?)?(\w+)/i,
    ~r/TRUNCATE\s+(?:TABLE\s+)?"?(?:public"?\."?)?(\w+)/i,
    ~r/(?:CREATE|DROP)\s+(?:OR\s+REPLACE\s+)?VIEW\s+(?>(?:IF\s+EXISTS\s+)?)"?(?:public"?\."?)?(\w+)/i
  ]

  @dml_sql [
    ~r/UPDATE\s+(?:ONLY\s+)?"?(?:public"?\."?)?(\w+)"?\s+(?:AS\s+\w+\s+)?(?:\w+\s+)?SET/i,
    ~r/INSERT\s+INTO\s+"?(?:public"?\."?)?(\w+)/i,
    ~r/DELETE\s+FROM\s+(?:ONLY\s+)?"?(?:public"?\."?)?(\w+)/i
  ]

  @index_sql [
    ~r/DROP\s+INDEX\s+(?:CONCURRENTLY\s+)?(?>(?:IF\s+EXISTS\s+)?)"?(?:public"?\."?)?(\w+)/i,
    ~r/ALTER\s+INDEX\s+(?>(?:IF\s+EXISTS\s+)?)"?(?:public"?\."?)?(\w+)/i
  ]

  @platform_sql [
    ~r/CREATE\s+EXTENSION/i,
    ~r/DROP\s+EXTENSION/i,
    ~r/(?:CREATE|DROP)\s+(?:OR\s+REPLACE\s+)?FUNCTION/i,
    ~r/(?:CREATE|DROP)\s+SCHEMA/i
  ]

  @doc """
  The tables a SQL string changes: plain names for DDL, `{:dml, table}` for
  a row change, `{:index, name}` for an index named alone, and
  `"schema_migrations"` for a database-wide statement.
  """
  def sql_tables(s) do
    tables =
      Enum.flat_map(@sql, fn re ->
        re |> Regex.scan(s, capture: :all_but_first) |> List.flatten()
      end)

    dml =
      Enum.flat_map(@dml_sql, fn re ->
        re |> Regex.scan(s, capture: :all_but_first) |> List.flatten()
      end)

    indexes =
      Enum.flat_map(@index_sql, fn re ->
        re |> Regex.scan(s, capture: :all_but_first) |> List.flatten()
      end)

    platform =
      if Enum.any?(@platform_sql, &Regex.match?(&1, s)), do: ["schema_migrations"], else: []

    Enum.map(tables, &String.downcase/1) ++
      Enum.map(dml, &{:dml, String.downcase(&1)}) ++
      Enum.map(indexes, &{:index, &1}) ++ platform
  end
end
