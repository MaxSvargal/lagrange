# protects: verification/FR-1090 and verification/FR-071 - this workspace bands its budget rows and caps every spec, as the owner decided
defmodule Ops.Gates.BudgetBandsTest do
  @moduledoc """
  The owner decisions of `budget-the-ratchets-with-headroom` live in the
  protected `.gatehouse.exs`; dropping one leaves every gate green, so
  this test reads the file and names each one.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  setup_all do
    {config, _binding} = Code.eval_file(Path.join(@root, ".gatehouse.exs"))
    %{config: config}
  end

  defp options(config, glob) do
    Enum.find_value(config[:bookkeeping][:ratchets], fn {globs, options} ->
      glob in List.wrap(globs) && options
    end)
  end

  test "budget rows carry their band and violation counts stay exact", %{config: config} do
    for glob <- ["docs/agents/bytes.ceiling", "ops/baselines/memory.tsv"],
        do: assert(options(config, glob)[:band] == {10, 512}, glob)

    for glob <- ["packages/*/options.ceiling", "ops/baselines/role_options.ceiling"],
        do: assert(options(config, glob)[:band] == {10, 1}, glob)

    assert options(config, "**/*.ceiling")[:band] == nil
  end

  test "one spec cap replaces the per-spec rows", %{config: config} do
    assert config[:openspec][:spec_cap] == 160_000
    assert config[:openspec][:bytes] == nil
    assert config[:docs][:count] == nil
    refute File.exists?(Path.join(@root, "openspec/specs/bytes.ceiling"))
    refute File.exists?(Path.join(@root, "docs/agents/rules.count"))
  end
end
