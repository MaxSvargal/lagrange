# guards: coding-loop/FR-10326 every hold the code places passes an until or a lifts form a
# lifter reads; plain ExUnit: a scan of the source, no rung of the ladder fits a code walk.
defmodule Lagrange.Loop.HoldLiftersScanTest do
  use ExUnit.Case, async: true

  # The lifts forms a lifter reads: HoldExpiry (itself), HoldLift (landed:, handed_back:,
  # at:, on-base:, archived:), FileHold.mirror (commit removing) and the person commands
  # HoldExpiry escalates past until.
  @lifters [
    "commit removing" | ~w(itself landed: handed_back: at: on-base: archived: resume repair)
  ]

  @lib Path.expand("../../../lib", __DIR__)

  defp places(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Ash]}, :create!]}, meta,
         [{:__aliases__, _, alias}, attrs, opts]} = node,
        acc ->
          if List.last(alias) == :Hold and Keyword.get(opts, :action) == :place,
            do: {node, [{meta[:line], attrs} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp pairs(attrs) do
    {_, found} =
      Macro.prewalk(attrs, [], fn
        {key, value} = node, acc when key in [:lifts, :until] -> {node, [{key, value} | acc]}
        node, acc -> {node, acc}
      end)

    found
  end

  defp attributes(ast) do
    {_, found} =
      Macro.prewalk(ast, %{}, fn
        {:@, _, [{name, _, [value]}]} = node, acc when is_binary(value) ->
          {node, Map.put(acc, name, value)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp literals(ast, attributes) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:@, _, [{name, _, nil}]} = node, acc -> {node, List.wrap(attributes[name]) ++ acc}
        bin, acc when is_binary(bin) -> {bin, [bin | acc]}
        {:<<>>, _, [bin | _]}, acc when is_binary(bin) -> {:lead, [bin | acc]}
        {:<>, _, [left, _]}, acc -> {[left], acc}
        node, acc -> {node, acc}
      end)

    found
  end

  defp lifted?(attrs, attributes) do
    found = pairs(attrs)

    cond do
      Keyword.has_key?(found, :until) ->
        true

      not Keyword.has_key?(found, :lifts) ->
        true

      true ->
        texts = found |> Keyword.get_values(:lifts) |> Enum.flat_map(&literals(&1, attributes))

        texts != [] and
          Enum.all?(texts, fn t -> Enum.any?(@lifters, &String.starts_with?(t, &1)) end)
    end
  end

  @tag scenario: "coding-loop/FR-10326/S3"
  test "coding-loop/FR-10326/S3 every hold placement names an until or a read lifts form" do
    found =
      for file <- Path.wildcard(Path.join(@lib, "**/*.ex")),
          ast = Code.string_to_quoted!(File.read!(file)),
          {line, attrs} <- places(ast),
          do: {Path.relative_to(file, @lib), line, lifted?(attrs, attributes(ast))}

    assert length(found) >= 10
    assert for({file, line, false} <- found, do: "#{file}:#{line}") == []
  end
end
