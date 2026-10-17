defmodule Axonn.ModelAccess.BackendTest do
  @moduledoc """
  The backend behaviour, its guarantee declaration, and availability reporting.

  ## Why the guarantee table is data rather than documentation

  `FR-014` requires that a guarantee a backend does *not* provide be an explicit
  property, "rather than leaving their absence indistinguishable from their
  having been collected". A table in a markdown file cannot be read at runtime,
  so a run could not record it; a table in a `@moduledoc` is the same. Encoding
  it as data is what makes the absence assertable -- and these tests are what
  keep the encoding honest.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a run is traceable end to end, from request to model call
  @moduletag scenario: "model-access/015-FR-002/S1"

  alias Axonn.ModelAccess.Backend

  describe "the guarantee declaration (T027, FR-014) (model-access/015-FR-002/S1)" do
    test "every guarantee is declared for every backend kind" do
      # The point of a closed table: a kind that simply *omits* a guarantee is
      # the failure mode FR-014 names. Absence must never be reachable.
      for kind <- Backend.kinds(), guarantee <- Backend.guarantees() do
        assert Backend.guarantee(kind, guarantee) != nil,
               "#{inspect(kind)} declares nothing for #{inspect(guarantee)} -- an " <>
                 "undeclared guarantee is indistinguishable from an unprovided one (FR-014)"
      end
    end

    test "a guarantee level is drawn from a closed vocabulary" do
      for kind <- Backend.kinds(), guarantee <- Backend.guarantees() do
        %{level: level} = Backend.guarantee(kind, guarantee)

        assert level in [:provided, :self_reported, :not_provided],
               "#{inspect(kind)}/#{inspect(guarantee)} declares #{inspect(level)}, " <>
                 "which is outside the closed vocabulary"
      end
    end

    # WHAT IT USED TO ASSERT: that `Backend.guarantee(:direct_api, g).level`
    # and `Backend.guarantee(:delegated_cli, g).level` differ for at least one
    # guarantee `g` -- i.e. that the table was not filled in by copy-paste and
    # FR-002's "MUST NOT present them as interchangeable" was not vacuous.
    #
    # WHAT WAS LOST: the whole subject. FR-002 requires two backend kinds and
    # names direct-API as one of them; D106 banned it, so there is exactly one
    # kind and "the two kinds differ" is not a weaker statement to make, it is
    # an unaskable question. The requirement is CONTRADICTED, not met -- see
    # `Axonn.ModelAccess.Backend`'s moduledoc. `docs/legacy/specify/015-model-access/spec.md`
    # still carries the old FR-002 text and needs amending; nothing under
    # `docs/legacy/specify/` was edited by this change.
    #
    # WHAT IT ASSERTS NOW: the honest successor property. The value of the old
    # test was never "two things differ" for its own sake -- it was that the
    # table must not silently claim guarantees the platform cannot honour. With
    # one kind, that becomes: the surviving kind must still DECLARE its gaps,
    # and `unmet/1` must still be able to report them.
    test "🔒 the only backend still declares gaps rather than claiming everything" do
      unmet = Backend.unmet(:delegated_cli)

      refute unmet == [],
             "the guarantee table declares the only backend fully provided, which " <>
               "makes FR-014 vacuous -- a delegated run would be recorded as if its " <>
               "opaque loop had been traced per call"
    end

    test "🔒 the delegated backend does not claim per-call tracing or observed consumption" do
      # The two FR-014 names explicitly.
      assert Backend.guarantee(:delegated_cli, :per_call_tracing).level == :not_provided

      assert Backend.guarantee(:delegated_cli, :consumption_measurement).level ==
               :self_reported
    end

    # ⚠️ NEW, and it exists because of what the removal cost. D106 records four
    # demotions caused by deleting the `direct_api` column; nothing asserted
    # them, so a later edit that "restored" `:provided` to any of these rows
    # would produce a guarantee no code can honour and no test would object.
    #
    # These four levels are now the PLATFORM's guarantee, not one backend's
    # among several. Each is pinned to the exact value D106 names.
    test "🔒 the four guarantees D106 demoted are recorded at their demoted level" do
      assert Backend.guarantee(:delegated_cli, :per_call_tracing).level == :not_provided,
             "per_call_tracing was :provided on the removed direct-API backend; the " <>
               "harness runs an opaque loop and cannot honour it"

      assert Backend.guarantee(:delegated_cli, :consumption_measurement).level ==
               :self_reported,
             "consumption_measurement was platform-observed from the provider's own " <>
               "usage report; the harness reports its own totals"

      assert Backend.guarantee(:delegated_cli, :cost_basis).level == :self_reported,
             "cost_basis was computed from a pricing database; `total_cost_usd` is " <>
               "the harness's own client-side estimate (FR-027)"

      assert Backend.guarantee(:delegated_cli, :prompt_version).level == :not_provided,
             "prompt_version was platform-injected and :self_reported; the harness " <>
               "owns its own prompts, so FR-034 has no carrier at all"
    end

    # The kinds list is the thing D106 narrowed. Asserted directly so that
    # re-adding a second kind is a deliberate, visible act rather than a
    # side effect of some other edit.
    test "🔒 :direct_api is not a backend kind any more (D106)" do
      assert Backend.kinds() == [:delegated_cli]

      refute :direct_api in Backend.kinds(),
             "calling an LLM over an HTTP API is banned (D106); a direct-API kind " <>
               "in this list would make that path configurable again"
    end

    test "run ownership is provided by both, and is not negotiable (FR-004)" do
      for kind <- Backend.kinds() do
        assert Backend.guarantee(kind, :run_ownership).level == :provided,
               "#{inspect(kind)} does not provide run ownership -- FR-004 admits no " <>
                 "backend that owns its own run"
      end
    end

    test "every declared guarantee carries a note explaining its level" do
      for kind <- Backend.kinds(), guarantee <- Backend.guarantees() do
        %{note: note} = Backend.guarantee(kind, guarantee)

        # ⚠️ Not `is_binary(note)` -- the compiler proves that always true from
        # the table's own literals and warns. What is NOT proven, and is the
        # actual risk, is a note left empty or filled with a placeholder.
        assert note != "",
               "#{inspect(kind)}/#{inspect(guarantee)} has no note; a bare level tells " <>
                 "an operator what is missing but not why"
      end
    end
  end

  describe "availability reporting (T028, FR-003) (model-access/015-FR-002/S1)" do
    test "🔒 absent, unauthenticated, and unsupported version are three distinct results" do
      # The whole of FR-003. Collapsing these into one "unavailable" is the
      # defect: an operator who reads "unavailable" cannot tell whether to
      # install something, supply a credential, or upgrade.
      reasons =
        for reason <- [:absent, :unauthenticated, :unsupported_version] do
          report = Backend.unavailable(:delegated_cli, reason, "detail")
          refute report.available?
          report.reason
        end

      assert reasons == [:absent, :unauthenticated, :unsupported_version]
      assert Enum.uniq(reasons) == reasons
    end

    test "an availability report is not a run failure (FR-003)" do
      # FR-003 requires the report arrive "before a run consumes execution
      # capacity", so it is a value, not an error raised from execution.
      report = Backend.unavailable(:delegated_cli, :absent, "no credential configured")

      assert %Backend.Availability{} = report
      assert report.backend == :delegated_cli
      assert report.detail == "no credential configured"
    end

    test "an available backend reports no reason" do
      report = Backend.available(:delegated_cli)

      assert report.available?
      assert report.reason == nil
    end

    test "🔒 an unavailability reason outside the closed set is rejected" do
      # Guards the vocabulary itself. Without this, a typo produces a report
      # that is `available? == false` with a reason nothing knows how to act on.
      assert_raise FunctionClauseError, fn ->
        Backend.unavailable(:delegated_cli, :probably_fine, "detail")
      end
    end

    test "🔒 unavailability requires a detail, so a bare reason cannot ship" do
      assert_raise FunctionClauseError, fn ->
        Backend.unavailable(:delegated_cli, :absent, "")
      end
    end
  end
end
