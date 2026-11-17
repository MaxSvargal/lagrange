defmodule Ops.LongPoleSplitTest do
  @moduledoc """
  The two long poles of the serial tail run as async modules: the kit build
  check one module per environment (`testing/FR-1337`), the one-compile race
  check in modules of at most five runs (`testing/FR-1338`).
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1337, testing/FR-1338
  # guards: a long pole folded back into one serial module, or a split that drops runs or compiles both environments in one module

  @root Path.expand("../..", __DIR__)
  @kit_modules %{
    "ops/test/test_kit_build_test.exs" => "prod",
    "ops/test/test_kit_reaches_the_test_build_test.exs" => "test"
  }
  @one_compile "packages/gatehouse/test/gatehouse/tests/lanes_one_compile_runs_*_test.exs"

  defp ast(path), do: @root |> Path.join(path) |> File.read!() |> Code.string_to_quoted!()

  defp collect(ast, fun) do
    ast |> Macro.prewalk([], fn node, acc -> {node, fun.(node) ++ acc} end) |> elem(1)
  end

  defp async(ast) do
    collect(ast, fn
      {:use, _, [{:__aliases__, _, [:ExUnit, :Case]}, opts]} -> [opts[:async]]
      _ -> []
    end)
  end

  defp moduletags(ast) do
    collect(ast, fn
      {:@, _, [{:moduletag, _, [opts]}]} when is_list(opts) -> Keyword.keys(opts)
      _ -> []
    end)
  end

  # The environment of each `ScratchProduct.build/2` call, aliased or not.
  defp builds(ast) do
    collect(ast, fn
      {{:., _, [{:__aliases__, _, parts}, :build]}, _, [_, env]} ->
        if List.last(parts) == :ScratchProduct, do: [env], else: []

      _ ->
        []
    end)
  end

  defp runs(ast) do
    collect(ast, fn
      {:@, _, [{:runs, _, [{:.., _, [first, last]}]}]} -> [Range.size(first..last//1)]
      _ -> []
    end)
  end

  @tag scenario: "testing/FR-1337/S3"
  test "testing/FR-1337/S3 the two environments compile apart" do
    for {path, env} <- @kit_modules do
      assert File.regular?(Path.join(@root, path)), "#{path} is missing"
      ast = ast(path)

      assert async(ast) == [true], "#{path} is not async: true"
      assert builds(ast) == [env], "#{path} compiles #{inspect(builds(ast))}, not only #{env}"
      assert :tmp_dir in moduletags(ast), "#{path} has no tmp_dir of its own"
    end

    tmp = "/scratch/product"

    for env <- ~w(test prod) do
      build_path = Ops.TestSupport.ScratchProduct.build_path(tmp, env)
      assert String.starts_with?(build_path, tmp <> "/"), build_path
    end
  end

  @tag scenario: "testing/FR-1338/S1"
  test "testing/FR-1338/S1 the runs add up to the base's" do
    modules = @root |> Path.join(@one_compile) |> Path.wildcard()

    counts =
      for path <- modules,
          do: {Path.basename(path), path |> File.read!() |> Code.string_to_quoted!()}

    for {name, ast} <- counts do
      assert async(ast) == [true], "#{name} is not async: true"
      assert [count] = runs(ast), "#{name} declares no @runs range"
      assert count <= 5, "#{name} holds #{count} runs"
    end

    total = counts |> Enum.flat_map(fn {_, ast} -> runs(ast) end) |> Enum.sum()
    assert total >= 20, "the split modules hold #{total} runs, the base held 20"
  end
end
