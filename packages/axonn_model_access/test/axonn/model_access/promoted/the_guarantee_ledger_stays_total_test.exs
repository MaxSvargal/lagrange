# day its change is archived, and nothing else in the daily suite grades this
# behaviour, so the file itself is the promotion target.

defmodule Contract.TheGuaranteeLedgerStaysTotalTest do
  @moduledoc """
  S5 — `model-access/move-what-is-not-the-cli-out-of-the-cli/S5`.

  > `guarantee/2` remains total over `kinds/0` x `guarantees/0`, and the four
  > guarantees `FR-014` records as LOST when `:direct_api` was banned are
  > asserted by a test rather than held only in a comment.

  This file grades the first half; `dropping_a_kind_is_not_a_silent_edit_test.exs`
  grades the second (S6).

  ## Why totality is the property, and not "the table has eight rows"

  `unmet/1` is `FR-014`'s write path: what it returns is recorded onto a run as
  the platform's stated gap. It builds that list by asking `guarantee/2` for
  every name in `guarantees/0`, and pattern-matches `%{level: level}` on each
  answer. So a **missing** entry is not a smaller list -- it is a `nil` reaching
  a map pattern, and `unmet/1` raises on the run it was recording.

  That is the failure mode worth a test: not a wrong level, but a hole. A hole
  appears the moment a guarantee name is added to the table's keys for one kind
  and not another, which is a one-line edit that compiles.

  ⚠️ **`nil` is not `:not_provided`.** The ledger's whole job is to distinguish
  "this backend does not provide it" from "nobody said". Asserting only that
  `guarantee/2` returns something would let the two collapse.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "model-access/move-what-is-not-the-cli-out-of-the-cli/S5"

  alias Axonn.ModelAccess.Backend

  describe "guarantee/2 is total over kinds x guarantees" do
    test "every kind answers for every guarantee" do
      for kind <- Backend.kinds(), name <- Backend.guarantees() do
        assert %{level: _level, note: _note} = Backend.guarantee(kind, name),
               "#{inspect(kind)} has no entry for #{inspect(name)}. " <>
                 "An absent entry is not :not_provided -- it is a nil reaching " <>
                 "unmet/1's map pattern, which raises on the run it was recording."
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/there-is-at-least-one"
    test "there is at least one kind and at least one guarantee to be total over" do
      # ⚠️ Vacuous truth is the way the assertion above dies quietly. Both
      # comprehensions over an empty list pass while the ledger says nothing.
      #
      # Counted rather than compared against `[]`: both functions return a
      # literal list, so the compiler folds `== []` to false and warns that the
      # check cannot fail. It can -- on a future edit, which is the only moment
      # this test is for.
      assert Enum.count(Backend.kinds()) > 0
      assert Enum.count(Backend.guarantees()) > 0
    end

    @tag subject: "Axonn.ModelAccess.Backend/every-level-is-one-of"
    test "every level is one of the three declared, and never nil" do
      levels =
        for kind <- Backend.kinds(),
            name <- Backend.guarantees(),
            uniq: true,
            do: Backend.guarantee(kind, name).level

      assert Enum.all?(levels, &(&1 in [:provided, :self_reported, :not_provided])),
             "undeclared levels in the table: #{inspect(levels -- [:provided, :self_reported, :not_provided])}"
    end

    @tag subject: "Axonn.ModelAccess.Backend/every-guarantee-carries-note-saying"
    test "every guarantee carries a note saying why, not just a level" do
      # A `:not_provided` with no reason is an assertion an operator cannot act
      # on. `FR-014` is about recording the gap, and a gap without a cause is
      # not recorded, only counted.
      for kind <- Backend.kinds(), name <- Backend.guarantees() do
        %{note: note} = Backend.guarantee(kind, name)

        # ⚠️ No `is_binary/1` here. Every note in the table is a literal string,
        # so the compiler proves that half always true and warns -- and the
        # warning is right: `String.trim/1` refuses a non-binary itself. What
        # is worth asserting is that the reason is not BLANK.
        assert String.trim(note) != "",
               "#{inspect(kind)}/#{inspect(name)} states a level with no reason"
      end
    end
  end

  describe "the ledger refuses what it does not know" do
    @tag subject: "Axonn.ModelAccess.Backend/undeclared-kind-does-not-answer"
    test "an undeclared kind does not answer" do
      # ⚠️ Guarded, so this raises rather than returning nil. A kind nobody
      # declared must not be able to acquire guarantees by being asked about.
      #
      # ⚠️ The atom arrives through `banned/0` rather than as a literal. Written
      # inline, the compiler proves the guard cannot match and emits a type
      # warning -- which is a fine thing to know and a bad thing to ship, since
      # `--warnings-as-errors` then fails the build on a passing test. The
      # indirection keeps the check at runtime, where an undeclared kind
      # actually arrives from.
      banned = banned()

      assert_raise FunctionClauseError, fn -> Backend.guarantee(banned, :cost_basis) end
      assert_raise FunctionClauseError, fn -> Backend.unmet(banned) end
    end

    @tag subject: "Axonn.ModelAccess.Backend/undeclared-guarantee-answers-nil-rather"
    test "an undeclared guarantee answers nil rather than inventing a level" do
      for kind <- Backend.kinds() do
        assert Backend.guarantee(kind, :guarantee_that_does_not_exist) == nil
      end
    end
  end

  # The kind `6871d717` banned. Opaque to the compiler on purpose; see above.
  defp banned, do: String.to_existing_atom("direct_api")

  describe "unmet/1 reads the table rather than a list of its own" do
    @tag subject: "Axonn.ModelAccess.Backend/unmet-1-is-exactly-non"
    test "unmet/1 is exactly the non-:provided rows, for every kind" do
      for kind <- Backend.kinds() do
        expected =
          Backend.guarantees()
          |> Enum.map(&{&1, Backend.guarantee(kind, &1)})
          |> Enum.reject(fn {_name, %{level: level}} -> level == :provided end)

        assert Backend.unmet(kind) == expected
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/unmet-1-does-not-raise"
    test "unmet/1 does not raise for any declared kind" do
      # The concrete consequence of a hole in the table: this is called on the
      # write path of a real run.
      for kind <- Backend.kinds() do
        assert is_list(Backend.unmet(kind))
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/nothing-reported-unmet-claims-to"
    test "nothing reported unmet claims to be :provided" do
      for kind <- Backend.kinds(), {name, %{level: level}} <- Backend.unmet(kind) do
        refute level == :provided, "#{inspect(name)} is reported unmet while claiming :provided"
      end
    end
  end
end
