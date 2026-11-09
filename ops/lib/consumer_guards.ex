defmodule Ops.ConsumerGuards do
  @moduledoc """
  The guards canary products run over their Lagrange dependency, each with
  the Lagrange check that finds the same problem in Lagrange's own tree
  (`testing/FR-1075`). The rows live in `ops/consumer_guards.exs`; a row's
  `check:` is `{:test, path}` or `{:step, name}`.
  """

  @rows "ops/consumer_guards.exs"

  # What a product test says when it reads Lagrange's tree.
  @reads ["deps/lagrange", "Lagrange.Product.framework_root", "LAGRANGE_PATH"]

  @doc "The rows of `root`'s `ops/consumer_guards.exs`, none when it has none."
  def rows(root) do
    path = Path.join(root, @rows)
    if File.regular?(path), do: path |> Code.eval_file() |> elem(0), else: []
  end

  @doc """
  A line per row of `rows` whose platform check names no test file under
  `root` and no step of `steps`, naming the product, the guard and the check.
  """
  def problems(rows, root, steps) do
    for row <- rows, problem <- [problem(row[:check], root, steps)], problem do
      "#{row[:product]} #{row[:guard]}: #{problem} (#{@rows})"
    end
  end

  defp problem({:test, path}, root, _steps) do
    if not File.regular?(Path.join(root, path)), do: "its check #{path} is not a file"
  end

  defp problem({:step, name}, _root, steps) do
    if name not in steps, do: "its check #{name} is no gate step"
  end

  defp problem(_check, _root, _steps), do: "its check names no gate step and no test file"

  @doc """
  The test files `output` reports failing in `product`'s suite in
  `checkout` that read Lagrange's tree and have no row in `rows`.
  """
  def unmirrored(product, checkout, output, rows) do
    guarded = for row <- rows, to_string(row[:product]) == to_string(product), do: row[:test]

    for path <- failing(output),
        not Enum.any?(guarded, &same?(&1, path)),
        source <- [read(checkout, path)],
        Enum.any?(@reads, &String.contains?(source, &1)),
        do: path
  end

  # ExUnit prints each failure's location on its own line under its name.
  defp failing(output) do
    ~r{^\s+(\S+_test\.exs):\d+}m
    |> Regex.scan(output, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
  end

  # An umbrella prints a path from its app's directory.
  defp same?(row_test, path),
    do: row_test == path or String.ends_with?(row_test, "/" <> path)

  defp read(checkout, path) do
    [Path.join(checkout, path) | Path.wildcard(Path.join([checkout, "apps", "*", path]))]
    |> Enum.find_value("", fn file ->
      case File.read(file) do
        {:ok, source} -> source
        {:error, _} -> nil
      end
    end)
  end
end
