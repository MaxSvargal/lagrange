defmodule Gatehouse.CompileCycleTest do
  @moduledoc """
  Gatehouse refers to no module of the test kit at compile time: the kit depends on Gatehouse,
  so such a reference recompiles both, and every app after them, on each build.
  """
  # protects: cut-the-loop-hosts-cpu-overhead-found-on-1212 task 1.2
  # guards: the compile references Mix recorded for this build; no ladder rung reads a manifest.
  use ExUnit.Case, async: true

  test "no gatehouse source refers to a test kit module at compile time" do
    manifest = Path.join(Mix.Project.manifest_path(), "compile.elixir")
    fields = manifest |> File.read!() |> :erlang.binary_to_term() |> Tuple.to_list()

    sources =
      Enum.find(fields, &(is_map(&1) and Enum.any?(Map.keys(&1), fn key -> is_binary(key) end)))

    cyclic =
      for {file, record} <- sources,
          module <- elem(record, 4),
          String.starts_with?(inspect(module), "LagrangeTestKit"),
          do: {file, module}

    assert cyclic == []
  end
end
