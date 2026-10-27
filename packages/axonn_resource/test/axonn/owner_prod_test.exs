defmodule Axonn.OwnerProdTest do
  @moduledoc "`testing/FR-082`: a `:prod` build of the owner seam has no owner lookup."
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-082/S2"
  test "compiled for :prod, the owner seam runs the call with no lookup" do
    source = File.read!(Path.expand("../../lib/axonn/owner.ex", __DIR__))
    prod = String.replace(source, "defmodule Axonn.Owner do", "defmodule Contract.ProdOwner do")
    test_env = Mix.env()

    [{module, beam}] =
      try do
        Mix.env(:prod)
        Code.compile_string(prod)
      after
        Mix.env(test_env)
      end

    {:ok, {_, [imports: imports]}} = :beam_lib.chunks(beam, [:imports])
    refute Enum.any?(imports, &match?({AxonnTestKit.Owner, _, _}, &1))
    refute {:erlang, :process_info, 2} in imports
    assert module.as(self(), fn -> :ran end) == :ran
  end
end
