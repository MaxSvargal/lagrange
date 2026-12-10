# guards: coding-loop/FR-2180 the runner names no turn kind in a branch, a comparison or a function head
defmodule Lagrange.Loop.RunnerNamesNoKindTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Config
  alias Lagrange.Loop.Turn.Registry

  @lib Path.expand("../../../lib/lagrange/loop", __DIR__)

  # Functions that branch on a vocabulary that shares words with the kinds: the finish's repair
  # kinds (`:review`, `:gate`, `:conflict`), the `:gate` rule of `Lagrange.Loop.Blocked.check/3`
  # and the `standing: [base_moved: :merge]` value of `coding-loop/FR-470`. None picks a turn kind.
  @homonyms [fix: 6, judge: 8, standing_merge: 3]

  defp names, do: Registry.names(Config.validate([]))

  defp sources do
    [Path.join(@lib, "runner.ex") | Path.wildcard(Path.join(@lib, "runner/*.ex"))]
  end

  # Every `{file, line, name}` where a branch, a comparison or a function head names a kind by
  # its atom: an argument of a `def` or `defp` head, a whole `case`, `cond`, `fn` or `receive`
  # clause pattern, and either side of `==`, `!=`, `===` and `!==` (an `if` or `unless` on a
  # comparison is the comparison). A literal nested in a tuple, a map or a call is the shape of
  # some data, not a kind; a function of `@homonyms` branches on a vocabulary of its own.
  defp findings(file, source) do
    names = names()
    ast = Code.string_to_quoted!(source, file: file, columns: false)

    {_ast, acc} =
      Macro.prewalk(ast, [], fn
        {def, _, [head | _]} = node, acc when def in [:def, :defp] ->
          if homonym?(head), do: {:skip, acc}, else: {node, acc ++ scan_tree(node, names, file)}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(acc)
  end

  defp homonym?({:when, _, [head | _]}), do: homonym?(head)
  defp homonym?({name, _, args}) when is_list(args), do: {name, length(args)} in @homonyms
  defp homonym?(_head), do: false

  defp scan_tree(def, names, file) do
    {_tree, acc} =
      Macro.prewalk(def, [], fn node, acc -> {node, acc ++ scan(node, names, file)} end)

    acc
  end

  defp scan({def, meta, [head | _]}, names, file) when def in [:def, :defp] do
    args =
      case head do
        {:when, _, [{_name, _, args} | _guards]} -> args
        {_name, _, args} when is_list(args) -> args
        _ -> []
      end

    named(args, names, file, meta[:line])
  end

  defp scan({:->, meta, [patterns, _body]}, names, file) when is_list(patterns),
    do: named(patterns, names, file, meta[:line])

  defp scan({op, meta, [left, right]}, names, file) when op in [:==, :!=, :===, :!==],
    do: named([left, right], names, file, meta[:line])

  defp scan(_node, _names, _file), do: []

  defp named(literals, names, file, line) do
    for atom <- List.wrap(literals), is_atom(atom), atom in names, do: {file, line, atom}
  end

  defp report(found) do
    Enum.map_join(found, "\n", fn {file, line, kind} ->
      "#{Path.relative_to_cwd(file)}:#{line} names the turn kind #{kind}"
    end)
  end

  @tag scenario: "coding-loop/FR-2180/S2"
  test "the runner names no turn kind" do
    found = Enum.flat_map(sources(), &findings(&1, File.read!(&1)))
    assert found == [], report(found)
  end

  @tag scenario: "coding-loop/FR-2180/S2"
  test "a comparison with a kind name is found, naming the file, the line and the kind" do
    source = """
    defmodule Fixture do
      def go(kind, st) do
        if kind == :review, do: st, else: nil
      end
    end
    """

    assert findings("runner.ex", source) == [{"runner.ex", 3, :review}]
  end

  @tag scenario: "coding-loop/FR-2180/S2"
  test "a function head and a case clause naming a kind are found" do
    source = """
    defmodule Fixture do
      defp go(:review, st), do: st

      defp to(kind) do
        case kind do
          :merge -> 1
          _ -> 2
        end
      end
    end
    """

    assert findings("runner.ex", source) == [{"runner.ex", 2, :review}, {"runner.ex", 6, :merge}]
  end
end
