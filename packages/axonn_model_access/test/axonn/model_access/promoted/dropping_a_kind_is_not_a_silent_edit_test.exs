# day its change is archived, and nothing else in the daily suite grades this
# behaviour, so the file itself is the promotion target.

defmodule Contract.DroppingAKindIsNotASilentEditTest do
  @moduledoc """
  `model-access/015-FR-002/S2` -- dropping a kind does not shorten the record
  of what it cost.

  The levels `:direct_api` held when it was removed are transcribed here, not
  derived from the table, so the test disagrees with the code when the code
  changes. `:api` returns at or above each; `:delegated_cli` keeps the levels
  its opaque loop allows.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "model-access/015-FR-002/S2"

  alias Axonn.ModelAccess.Backend

  @recorded_when_removed [
    {:per_call_tracing, :provided, :not_provided},
    {:consumption_measurement, :provided, :self_reported},
    {:cost_basis, :provided, :self_reported},
    {:prompt_version, :self_reported, :not_provided}
  ]

  @rank %{not_provided: 0, self_reported: 1, provided: 2}

  describe "the returning kind is compared with the recorded levels" do
    @tag subject: "Axonn.ModelAccess.Backend/api-provides-the-four"
    test ":api provides each of the four" do
      for {name, _recorded, _delegated} <- @recorded_when_removed do
        assert %{level: :provided} = Backend.guarantee(:api, name),
               "#{inspect(name)} is below :provided on :api"
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/no-returning-level-below-recorded"
    test "no returning level is below the level recorded when the kind was removed" do
      for {name, recorded, _delegated} <- @recorded_when_removed do
        returning = Backend.guarantee(:api, name).level

        assert @rank[returning] >= @rank[recorded],
               "#{inspect(name)} returns on :api at #{inspect(returning)}, below the " <>
                 "#{inspect(recorded)} recorded when :direct_api was removed"
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/each-of-four-was-genuinely"
    test "each of the four was a loss on the delegated CLI, so the record is of a loss" do
      for {name, recorded, delegated} <- @recorded_when_removed do
        refute recorded == delegated, "#{inspect(name)} is recorded as dropped but did not drop"
      end
    end
  end

  describe "the delegated CLI keeps its levels" do
    @tag subject: "Axonn.ModelAccess.Backend/each-of-four-sits-at-delegated-level"
    test "each of the four sits at the level the delegated CLI's opaque loop allows" do
      for {name, _recorded, delegated} <- @recorded_when_removed do
        assert %{level: ^delegated} = Backend.guarantee(:delegated_cli, name)
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/recorded-gap-is-exactly-these"
    test "the delegated CLI's recorded gap is exactly these four" do
      assert Backend.unmet(:delegated_cli)
             |> Enum.map(fn {name, _guarantee} -> name end)
             |> Enum.sort() ==
               @recorded_when_removed
               |> Enum.map(fn {name, _recorded, _delegated} -> name end)
               |> Enum.sort()
    end

    @tag subject: "Axonn.ModelAccess.Backend/api-records-no-gap"
    test ":api records no gap" do
      assert Backend.unmet(:api) == []
    end
  end

  describe "the removed kind stays removed" do
    @tag subject: "Axonn.ModelAccess.Backend/no-guarantee-row-still-carries"
    test "no row answers for :direct_api" do
      removed = removed()
      refute removed in Backend.rows()

      for name <- Backend.guarantees() do
        assert_raise FunctionClauseError, fn -> Backend.guarantee(removed, name) end
      end
    end
  end

  defp removed, do: String.to_existing_atom("direct_api")
end
