# day its change is archived, and nothing else in the daily suite grades this
# behaviour, so the file itself is the promotion target.

defmodule Contract.DroppingAKindIsNotASilentEditTest do
  @moduledoc """
  S6 — `model-access/move-what-is-not-the-cli-out-of-the-cli/S6`.

  > The four dropped guarantee levels recorded at `backend.ex:154-157` are
  > asserted as values, so a future edit that quietly restores one of them to
  > `:provided` fails a test rather than shortening the record.

  ## This is the replacement for a struck decision, and it is the stronger check

  The change that owns this file originally proposed keeping `:direct_api` as a
  declared kind with no implementation, so the guarantees lost with it stayed
  visible in the ledger. That decision was **STRUCK on 2026-09-04**: the
  collapse had already happened. Commit `6871d717` removed the kind from
  `@kinds`, from all eight `@guarantee_table` rows, and from `Guard.verify!/1`,
  and a test already asserts the removal. Restoring the kind inside a
  behaviour-preserving change would have altered what `unmet/1` returns on every
  run -- see `scr/001`.

  What D5 was protecting is real, though, and survived the strike: **four of the
  eight rows lost a higher level when the second column was deleted.**

      per_call_tracing         :provided      -> :not_provided
      consumption_measurement  :provided      -> :self_reported
      cost_basis               :provided      -> :self_reported
      prompt_version           :self_reported -> :not_provided

  That is the platform's guarantee genuinely dropping, not merely relocating.
  And it is currently held in a **comment** -- which is exactly the artefact
  that goes stale without anyone noticing, because nothing reads it.

  So the four levels are asserted here as values read from the ledger itself.
  An operator finding four unmet guarantees on every run can see they are the
  designed state; and an edit that quietly raises one of them back to
  `:provided` -- which would silently shorten `FR-014`'s recorded gap and make
  the platform claim a guarantee it does not deliver -- fails here.

  ⚠️ These assertions are deliberately **not** derived from the table. Deriving
  them would only prove the table equals itself. They are transcribed from the
  contract, so the test disagrees with the code when the code changes.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "model-access/move-what-is-not-the-cli-out-of-the-cli/S6"

  alias Axonn.ModelAccess.Backend

  # ⚠️ Transcribed, not computed. See the moduledoc.
  @dropped_when_direct_api_was_banned [
    {:per_call_tracing, :provided, :not_provided},
    {:consumption_measurement, :provided, :self_reported},
    {:cost_basis, :provided, :self_reported},
    {:prompt_version, :self_reported, :not_provided}
  ]

  describe "the four dropped levels are values, not a comment" do
    test "each of the four sits at the level the ban left it at" do
      for {name, was, now} <- @dropped_when_direct_api_was_banned do
        assert %{level: ^now} = Backend.guarantee(:delegated_cli, name),
               "#{inspect(name)} is no longer #{inspect(now)}. It dropped from " <>
                 "#{inspect(was)} to #{inspect(now)} when :direct_api was banned; " <>
                 "an edit that moves it is a change to what the platform promises, " <>
                 "and must say so rather than shorten FR-014's recorded gap."
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/none-of-four-has-been"
    test "⚠️ none of the four has been quietly restored to :provided" do
      # The specific edit this file exists to catch. Stated separately from the
      # assertion above so the failure names the hazard rather than a mismatch.
      for {name, _was, _now} <- @dropped_when_direct_api_was_banned do
        refute Backend.guarantee(:delegated_cli, name).level == :provided,
               "#{inspect(name)} now claims :provided. The delegated CLI did not " <>
                 "acquire this guarantee -- it was lost with the direct-API backend. " <>
                 "Claiming it makes the platform promise something it does not deliver."
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/each-of-four-was-genuinely"
    test "each of the four was genuinely higher before, so the record is of a LOSS" do
      # Guards the transcription itself: a row listed here whose `was` equals
      # its `now` was never a loss, and its presence would pad the record.
      for {name, was, now} <- @dropped_when_direct_api_was_banned do
        refute was == now, "#{inspect(name)} is recorded as dropped but did not drop"
      end
    end
  end

  describe "the loss is what a run actually records" do
    @tag subject: "Axonn.ModelAccess.Backend/all-four-appear-in-unmet"
    test "all four appear in unmet/1, which is FR-014's write path" do
      unmet_names = Enum.map(Backend.unmet(:delegated_cli), fn {name, _guarantee} -> name end)

      for {name, _was, _now} <- @dropped_when_direct_api_was_banned do
        assert name in unmet_names,
               "#{inspect(name)} dropped below :provided but is not reported unmet, " <>
                 "so the run records a shorter gap than the platform actually has"
      end
    end

    @tag subject: "Axonn.ModelAccess.Backend/recorded-gap-is-exactly-these"
    test "the recorded gap is exactly these four and nothing else" do
      # ⚠️ Both directions. A fifth unmet guarantee is a regression in the
      # delegated backend rather than the designed state, and would otherwise
      # hide inside a list nobody counts.
      assert Backend.unmet(:delegated_cli)
             |> Enum.map(fn {name, _guarantee} -> name end)
             |> Enum.sort() ==
               @dropped_when_direct_api_was_banned
               |> Enum.map(fn {name, _was, _now} -> name end)
               |> Enum.sort()
    end

    @tag subject: "Axonn.ModelAccess.Backend/four-surviving-provided-guarantees-are"
    test "the four surviving :provided guarantees are named, so a loss cannot pass as designed" do
      # The complement. Without this, a guarantee sliding from :provided to
      # :self_reported would only widen the "designed" list above.
      provided =
        Backend.guarantees()
        |> Enum.filter(&(Backend.guarantee(:delegated_cli, &1).level == :provided))
        |> Enum.sort()

      assert provided == [:cancellation, :cost_cap, :model_identity, :run_ownership]
    end
  end

  describe "the kind stays collapsed" do
    @tag subject: "Axonn.ModelAccess.Backend/direct-api-kind-is-gone"
    test "the direct-API kind is gone and is not to be restored" do
      # ⚠️ The strike, asserted. Restoring `:direct_api` would change `unmet/1`
      # on every run -- a behaviour change, which is what SCR-001 refused to
      # smuggle into a move.
      refute :direct_api in Backend.kinds()
      assert Backend.kinds() == [:delegated_cli]
    end

    @tag subject: "Axonn.ModelAccess.Backend/no-guarantee-row-still-carries"
    test "no guarantee row still carries an entry for the banned kind" do
      # A row keeping a stale `direct_api:` entry would answer for a kind
      # `kinds/0` denies, which is the ledger disagreeing with itself.
      #
      # ⚠️ The atom arrives through `banned/0`, not as a literal: written inline
      # the compiler proves `guarantee/2`'s `when kind in @kinds` guard cannot
      # match and emits a type warning, which `--warnings-as-errors` turns into
      # a failed build on a passing test. The indirection keeps the refusal
      # where it belongs -- at runtime, which is where an undeclared kind
      # actually arrives from.
      banned = banned()

      for name <- Backend.guarantees() do
        assert_raise FunctionClauseError, fn -> Backend.guarantee(banned, name) end
      end
    end
  end

  # The kind `6871d717` banned. Opaque to the compiler on purpose; see above.
  defp banned, do: String.to_existing_atom("direct_api")
end
