defmodule KeepOlderPinsWritingTheSharedStoreTest do
  # protects: coding-loop/FR-10462 a loop store migration that adds or
  # modifies a column to `null: false` without a `default:` is refused,
  # unless the same or a later migration gives the column a default or the
  # file carries `# every pin writes: REASON`; coding-loop/FR-10460
  # holds.until keeps a database default. Plain ExUnit: it reads migration
  # sources, with no resource the kit's rungs declare.
  use ExUnit.Case, async: true

  @dir Path.expand("../priv/repo/migrations", __DIR__)
  @marker ~r/^\s*# every pin writes: \S/m

  @tag scenario: "coding-loop/FR-10462/S1"
  test "no loop store migration makes a column NOT NULL that an older pin leaves unset" do
    sources =
      for path <- @dir |> File.ls!() |> Enum.sort(),
          String.ends_with?(path, ".exs"),
          do: {path, File.read!(Path.join(@dir, path))}

    assert refused(sources) == []
  end

  @tag scenario: "coding-loop/FR-10462/S1"
  test "the rule on each form of a forward alter" do
    cases = [
      {[alter("modify(:until, :utc_datetime_usec, null: false)")],
       [{"1_a.exs", "holds", :until}]},
      {[alter("add(:kind, :text, null: false)")], [{"1_a.exs", "holds", :kind}]},
      {[alter("add(:kind, :text, null: false, default: \"code\")")], []},
      {[alter("modify(:until, :utc_datetime_usec, null: false, default: nil)")],
       [{"1_a.exs", "holds", :until}]},
      {[alter("add(:kind, :text)")], []},
      {[
         alter(
           "modify(:until, :utc_datetime_usec, null: false)",
           "# every pin writes: Bound sets it\n"
         )
       ], []},
      {[
         alter("modify(:until, :utc_datetime_usec, null: false)"),
         alter(~S|modify(:until, :utc_datetime_usec, default: fragment("now()"))|)
       ], []},
      {[
         alter(~S|modify(:until, :utc_datetime_usec, default: fragment("now()"))|),
         alter("modify(:until, :utc_datetime_usec, null: false)")
       ], [{"2_a.exs", "holds", :until}]},
      {[
         "defmodule M do\n  def up, do: :ok\n\n  def down do\n    alter table(:holds) do\n      modify(:until, :utc_datetime_usec, null: false)\n    end\n  end\nend\n"
       ], []}
    ]

    for {bodies, expected} <- cases do
      sources = bodies |> Enum.with_index(1) |> Enum.map(fn {body, i} -> {"#{i}_a.exs", body} end)
      assert refused(sources) == expected, inspect(bodies)
    end
  end

  @tag scenario: "coding-loop/FR-10460/S1"
  test "holds.until carries a database default for writers that leave it unset" do
    sources =
      for path <- @dir |> File.ls!() |> Enum.sort(),
          String.ends_with?(path, ".exs"),
          do: {path, File.read!(Path.join(@dir, path))}

    assert Enum.any?(defaults(sources), &match?({_, "holds", :until}, &1))
  end

  defp alter(op, prefix \\ ""),
    do:
      "#{prefix}defmodule M do\n  def up do\n    alter table(:holds) do\n      #{op}\n    end\n  end\nend\n"

  defp refused(sources) do
    defaults = defaults(sources)

    for {file, source} <- sources,
        not Regex.match?(@marker, source),
        {table, column, opts} <- columns(source),
        Keyword.get(opts, :null) == false and Keyword.get(opts, :default) == nil,
        not Enum.any?(defaults, fn {later, t, c} ->
          later >= file and {t, c} == {table, column}
        end),
        do: {file, table, column}
  end

  defp defaults(sources) do
    for {file, source} <- sources,
        {table, column, opts} <- columns(source),
        Keyword.get(opts, :default) != nil,
        do: {file, table, column}
  end

  defp columns(source) do
    {:ok, ast} = Code.string_to_quoted(source)

    for {:alter, _, [{:table, _, [table | _]}, [do: block]]} <- forward(ast),
        {op, _, [column, _type, opts]} <- statements(block),
        op in [:add, :modify] and is_list(opts),
        do: {to_string(table), column, opts}
  end

  defp forward(ast) do
    {_, bodies} =
      Macro.prewalk(ast, %{}, fn
        {:def, _, [{name, _, args}, [do: body]]} = node, acc
        when name in [:up, :change] and args in [nil, []] ->
          {node, Map.put(acc, name, body)}

        node, acc ->
          {node, acc}
      end)

    bodies |> Map.get(:up, Map.get(bodies, :change)) |> statements()
  end

  defp statements({:__block__, _, statements}), do: statements
  defp statements(nil), do: []
  defp statements(single), do: [single]
end
