defmodule Lagrange.ModelAccess.BackendTest do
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

  alias Lagrange.ModelAccess.Backend

  describe "the guarantee declaration (T027, FR-014) (model-access/015-FR-002/S1)" do
    @tag subject: "Lagrange.ModelAccess.Backend/guarantee-declared-backend-kind"
    test "every guarantee is declared for every backend kind" do
      # The point of a closed table: a kind that simply *omits* a guarantee is
      # the failure mode FR-014 names. Absence must never be reachable.
      for kind <- Backend.kinds(), guarantee <- Backend.guarantees() do
        assert Backend.guarantee(kind, guarantee) != nil,
               "#{inspect(kind)} declares nothing for #{inspect(guarantee)} -- an " <>
                 "undeclared guarantee is indistinguishable from an unprovided one (FR-014)"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/guarantee-level-drawn-closed-vocabulary"
    test "a guarantee level is drawn from a closed vocabulary" do
      for kind <- Backend.kinds(), guarantee <- Backend.guarantees() do
        %{level: level} = Backend.guarantee(kind, guarantee)

        assert level in [:provided, :self_reported, :not_provided],
               "#{inspect(kind)}/#{inspect(guarantee)} declares #{inspect(level)}, " <>
                 "which is outside the closed vocabulary"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/two-kinds-interchangeable-they-differ"
    test "🔒 the two kinds are not interchangeable: they differ in a guarantee (FR-002)" do
      differing =
        Enum.filter(Backend.guarantees(), fn name ->
          Backend.guarantee(:delegated_cli, name).level != Backend.guarantee(:api, name).level
        end)

      refute differing == [],
             "the table declares :delegated_cli and :api alike for every guarantee, " <>
               "which presents them as interchangeable where they differ"
    end

    @tag subject: "Lagrange.ModelAccess.Backend/delegated-backend-still-declares-gaps"
    test "🔒 the delegated backend still declares gaps rather than claiming everything" do
      refute Backend.unmet(:delegated_cli) == [],
             "the guarantee table declares the delegated CLI fully provided, which " <>
               "makes FR-014 vacuous for an opaque loop"
    end

    @tag subject: "Lagrange.ModelAccess.Backend/delegated-backend-claim-per-call"
    test "🔒 the delegated backend does not claim per-call tracing or observed consumption" do
      assert Backend.guarantee(:delegated_cli, :per_call_tracing).level == :not_provided

      assert Backend.guarantee(:delegated_cli, :consumption_measurement).level ==
               :self_reported
    end

    @tag subject: "Lagrange.ModelAccess.Backend/agent-kinds-delegated-cli-api"
    test "🔒 the agent kinds are the delegated CLI and the API" do
      assert Backend.kinds() == [:delegated_cli, :api]
    end

    @tag subject: "Lagrange.ModelAccess.Backend/row-states-where-loop-runs"
    test "🔒 every row states where its loop runs" do
      assert Map.new(Backend.rows(), &{&1, Backend.loop(&1)}) == %{
               delegated_cli: :harness,
               api: :platform,
               openai_compatible: :platform,
               app_gateway: :none,
               image_generation: :none,
               media_openai: :none
             }
    end

    @tag subject: "Lagrange.ModelAccess.Backend/row-total-over-guarantees-agent"
    test "every row is total over the guarantees, not only the agent kinds" do
      for row <- Backend.rows(), name <- Backend.guarantees() do
        assert %{level: _level, note: _note} = Backend.guarantee(row, name),
               "#{inspect(row)} declares nothing for #{inspect(name)}"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/media-provider-row-total"
    test "a routed media provider is a row of its own, total over the guarantees" do
      LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
        Lagrange.ModelAccess.Media => [routes: %{video: {LagrangeMedia.Providers.Fake, []}}]
      })

      assert :media_fake in Backend.rows()
      assert Backend.loop(:media_fake) == :none
      assert Backend.recorded_as(:media_fake) == :platform_tool

      for name <- Backend.guarantees() do
        assert %{level: level, note: note} = Backend.guarantee(:media_fake, name)
        assert level in [:provided, :self_reported, :not_provided] and note != ""
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/run-ownership-provided-both-negotiable"
    test "run ownership is provided by both, and is not negotiable (FR-004)" do
      for kind <- Backend.kinds() do
        assert Backend.guarantee(kind, :run_ownership).level == :provided,
               "#{inspect(kind)} does not provide run ownership -- FR-004 admits no " <>
                 "backend that owns its own run"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/declared-guarantee-carries-note-explaining"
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
    @tag subject: "Lagrange.ModelAccess.Backend/absent-unauthenticated-unsupported-version-three"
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

    @tag subject: "Lagrange.ModelAccess.Backend/availability-report-run-failure-fr"
    test "an availability report is not a run failure (FR-003)" do
      # FR-003 requires the report arrive "before a run consumes execution
      # capacity", so it is a value, not an error raised from execution.
      report = Backend.unavailable(:delegated_cli, :absent, "no credential configured")

      assert %Backend.Availability{} = report
      assert report.backend == :delegated_cli
      assert report.detail == "no credential configured"
    end

    @tag subject: "Lagrange.ModelAccess.Backend/available-backend-reports-reason"
    test "an available backend reports no reason" do
      report = Backend.available(:delegated_cli)

      assert report.available?
      assert report.reason == nil
    end

    @tag subject: "Lagrange.ModelAccess.Backend/unavailability-reason-outside-closed-set"
    test "🔒 an unavailability reason outside the closed set is rejected" do
      # Guards the vocabulary itself. Without this, a typo produces a report
      # that is `available? == false` with a reason nothing knows how to act on.
      # Called through apply/3: the reason is out of the type on purpose, and
      # the compiler would otherwise refuse the call before the test runs.
      assert_raise FunctionClauseError, fn ->
        apply(Backend, :unavailable, [:delegated_cli, :probably_fine, "detail"])
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/unavailability-requires-detail-bare-reason"
    test "🔒 unavailability requires a detail, so a bare reason cannot ship" do
      assert_raise FunctionClauseError, fn ->
        Backend.unavailable(:delegated_cli, :absent, "")
      end
    end
  end
end
