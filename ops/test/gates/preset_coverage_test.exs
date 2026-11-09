defmodule Ops.Gates.PresetCoverageTest do
  use ExUnit.Case, async: true

  test "Lagrange's gates run every product preset step or name why not" do
    for gate <- [:precommit, :prepush] do
      names = Enum.map(Ops.Gates.steps(gate), & &1.name)

      preset =
        gate |> then(&Gatehouse.Steps.preset(:product, &1)) |> Gatehouse.Steps.build()

      for %{name: name} <- preset do
        assert name in names or Map.has_key?(Ops.Gates.preset_skips(), name),
               "#{gate} lacks the preset's #{name} and names no reason"

        refute name in names and Map.has_key?(Ops.Gates.preset_skips(), name),
               "#{gate} runs #{name}; drop its preset skip"
      end
    end
  end
end
