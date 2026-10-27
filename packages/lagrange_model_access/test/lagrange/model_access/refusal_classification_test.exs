defmodule Lagrange.ModelAccess.RefusalClassificationTest do
  @moduledoc """
  Provider refusals held apart from failures of the work.

  `FR-007` requires a provider-side refusal -- rate limit, quota, outage,
  authentication -- be distinguished from "a failure of the work being
  performed, so the former is retriable and is not reported as a defect in a
  generated artifact".

  Two claims, and they need different tests. Retriability is a property of the
  classification and is asserted directly. **Not reported as a defect** is an
  absence, and an absence assertion passes just as happily against total loss
  as against correct behaviour (R23's corollary). So every test below that
  asserts a refusal is not a defect is paired with one asserting the refusal
  *is* recorded as a refusal -- the shape T057's funding tests took.

  ## ⚠️ The measurement that shaped this

  MEASURED against the `claude` CLI v2.1.41 binary, the complete set of
  `type: "result"` subtypes it can emit is exactly five:

      success  error_during_execution  error_max_turns
      error_max_budget_usd  error_max_structured_output_retries

  **None of them names a provider refusal.** And the shape a refusal actually
  takes is worse than that: probed twice against a live CLI with an invalid
  `ANTHROPIC_API_KEY`, a 401 arrived as

      subtype: "success", is_error: true, stop_reason: "stop_sequence"

  after 185.1s and 177.9s of internal retries, with the provider's error text
  delivered as the assistant's **answer**. So a refusal is not merely
  indistinguishable from a work failure -- read by subtype alone it is
  indistinguishable from a **success**, and the refusal becomes the artifact.

  `classify_result/1` therefore reads `subtype`, `is_error`, and the payload.
  ⚠️ No single field is authoritative: `subtype` is right for the capped-run
  case that `classify_result/1`'s own moduledoc was built on and wrong here;
  `is_error` is right here and wrong there.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a provider refusal is retriable and recorded, never a defect in the work

  alias Lagrange.ModelAccess.Backend

  describe "the refusal vocabulary (T059, FR-007)" do
    @tag subject: "Lagrange.ModelAccess.Backend/reason-fr-007-names-name"
    test "🔒 every reason FR-007 names by name is a member" do
      # ⚠️ Asserted against the four words the requirement itself uses. A test
      # that read the list back off `Backend.refusal_reasons/0` and checked it
      # against itself would pass with the list empty.
      for reason <- [:rate_limit, :quota, :outage, :authentication] do
        assert reason in Backend.refusal_reasons(),
               "`FR-007` names #{inspect(reason)} as a provider refusal, and the " <>
                 "vocabulary omits it -- so it would be classified as a defect in " <>
                 "the work instead"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/refusal-retriable-half-fr-007"
    test "🔒 a refusal is retriable, which is the half of FR-007 that is not an absence" do
      for reason <- Backend.refusal_reasons() do
        assert Backend.refusal(reason, "detail").retriable?,
               "#{inspect(reason)} is a provider refusal that FR-007 calls " <>
                 "retriable, and it is not marked so"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/refusal-requires-detail-bare-reason"
    test "🔒 a refusal requires a detail, so a bare reason cannot ship" do
      # Same rule `unavailable/3` already enforces: the reason names the class
      # of problem, the detail names the instance, and the instance is what an
      # operator acts on.
      # ⚠️ Routed through a runtime value. Passing the literal makes the
      # compiler prove the clause cannot match and emit a type warning, which
      # is a compile-time result rather than the runtime one being asserted.
      blank = String.duplicate("x", 0)
      assert_raise FunctionClauseError, fn -> Backend.refusal(:rate_limit, blank) end
      assert_raise FunctionClauseError, fn -> Backend.refusal(:rate_limit, nil_detail()) end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/reason-outside-closed-set-rejected"
    test "🔒 a reason outside the closed set is rejected rather than accepted" do
      outside = String.to_atom("the_model_was_wrong_#{System.unique_integer([:positive])}")
      assert_raise FunctionClauseError, fn -> Backend.refusal(outside, "d") end
    end
  end

  describe "a refusal is not a defect in the work (FR-007)" do
    @tag subject: "Lagrange.ModelAccess.Backend/refusal-recorded-rather-silently-dropped"
    test "🔒 ...and the refusal IS recorded, rather than silently dropped" do
      # ⚠️ This is the test that keeps the one above from passing against total
      # loss. "Not a defect" is satisfied by recording nothing at all, which
      # would lose the operator's only signal that a provider refused.
      for reason <- Backend.refusal_reasons() do
        report = Backend.refusal(reason, "the provider said no")

        assert report.reason == reason
        assert report.detail == "the provider said no"
        assert report.retriable?
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/work-failure-refusal-split-vacuous"
    test "🔒 a work failure is not a refusal, so the split is not vacuous" do
      # Without this, classifying EVERYTHING as a refusal would satisfy every
      # assertion above -- and no run would ever record a defect again.
      refute Backend.refusal?(:failed),
             "an execution outcome was classified as a provider refusal, which " <>
               "would make every failing run look retriable"
    end
  end

  describe "the delegated harness cannot report a refusal by result subtype (T059)" do
    @doc_subtypes ~w(
      success error_during_execution error_max_turns
      error_max_budget_usd error_max_structured_output_retries
    )

    @tag subject: "Lagrange.ModelAccess.Backend/observed-result-subtype-classifies-refusal"
    test "🔒 no observed result subtype classifies as a refusal" do
      # MEASURED from the v2.1.41 binary -- see the moduledoc. This asserts the
      # measurement rather than a hope: if a future CLI adds a refusal subtype,
      # this fails and the vocabulary gets extended deliberately instead of a
      # refusal quietly arriving as `{:failed, subtype}`.
      for subtype <- @doc_subtypes do
        {classification, _harness} =
          Lagrange.ModelAccess.Cli.Events.classify_result(%{
            "type" => "result",
            "subtype" => subtype
          })

        refute match?({:refused, _}, classification),
               "#{subtype} classified as a provider refusal, but no observed " <>
                 "result subtype names one -- see the moduledoc measurement"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/measured-401-arrives-wearing-subtype"
    test "🔒 MEASURED: a 401 arrives wearing subtype \"success\" and is NOT a success" do
      # ⚠️ This is the whole of T059's finding, captured verbatim. Probed twice
      # against v2.1.41 with an invalid ANTHROPIC_API_KEY: after 185s of
      # internal retries the harness emitted `subtype: "success"` with
      # `is_error: true`, and delivered the provider's 401 as the assistant's
      # ANSWER TEXT.
      #
      # Reading `subtype` alone -- which `classify_result/1` did, and which its
      # own moduledoc argues for on the strength of the capped-run measurement
      # -- records this as a fully successful run whose work product is the
      # provider's error message. That is `FR-007`'s defect exactly: the
      # refusal does not merely get reported IN the artifact, it BECOMES the
      # artifact.
      event = %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => true,
        "stop_reason" => "stop_sequence",
        "num_turns" => 1,
        "total_cost_usd" => 0,
        "result" =>
          ~s(Failed to authenticate. API Error: 401 {"type":"error","error":) <>
            ~s({"type":"authentication_error","message":"API key is invalid."}})
      }

      assert {{:refused, refusal}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(event)

      assert refusal.reason == :authentication,
             "a 401 must name authentication so an operator replaces the credential " <>
               "rather than waiting for a retry that can never succeed"

      assert refusal.retriable?
    end

    @tag subject: "Lagrange.ModelAccess.Backend/genuine-success-still-success-refusal"
    test "🔒 a genuine success is still a success, so the refusal check is not vacuous" do
      # Without this, classifying every result as a refusal satisfies the test
      # above and no run ever completes.
      assert {{:ok, :success}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(%{
                 "type" => "result",
                 "subtype" => "success",
                 "is_error" => false,
                 "result" => "here is the haiku you asked for"
               })
    end

    @tag subject: "Lagrange.ModelAccess.Backend/error-alone-make-run-refusal"
    test "🔒 is_error alone does not make a run a refusal" do
      # ⚠️ The over-reach guard. `is_error: true` with no provider status is
      # the WORK failing, and marking it retriable would loop on a real defect
      # forever while recording no defect at all.
      #
      # ⚠️ **Subtype `"success"` is load-bearing here, and was got wrong once.**
      # An earlier draft used `error_during_execution`, which never reaches the
      # refusal check at all -- that subtype routes straight to `{:failed, _}`
      # on its own. MEASURED: with the status match replaced by a hardcoded
      # 401, that draft still passed 18/18 while every `is_error: true` run was
      # being reclassified as an authentication refusal. The guard was inert.
      assert {{:ok, :success}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(%{
                 "type" => "result",
                 "subtype" => "success",
                 "is_error" => true,
                 "result" => "the tool call raised ArgumentError and the turn stopped"
               }),
             "a work failure carrying no provider status was classified as a " <>
               "provider refusal -- every failing run would be marked retriable " <>
               "and no defect would ever be recorded"
    end

    @tag subject: "Lagrange.ModelAccess.Backend/unrelated-subtype-still-routes-work"
    test "🔒 an unrelated subtype still routes to the work-failure path" do
      # Pins what the test above deliberately does NOT cover, so the two are
      # not confused for each other again.
      assert {{:failed, "error_during_execution"}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(%{
                 "type" => "result",
                 "subtype" => "error_during_execution",
                 "is_error" => true,
                 "result" => "the tool call raised ArgumentError"
               })
    end

    @tag subject: "Lagrange.ModelAccess.Backend/status-mentioned-legitimate-output-become"
    test "🔒 a status mentioned in legitimate output does not become a refusal" do
      # The mirror of the guard above. A run whose actual work product
      # discusses an HTTP 429 must not be reclassified as having been refused.
      assert {{:ok, :success}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(%{
                 "type" => "result",
                 "subtype" => "success",
                 "is_error" => false,
                 "result" => "Your handler should retry on API Error: 429 responses."
               })
    end
  end

  describe "the refusal taxonomy is keyed on an HTTP status (T059)" do
    @tag subject: "Lagrange.ModelAccess.Backend/status-fr-007-names-classifies"
    test "🔒 each status FR-007 names classifies as its own reason" do
      for {status, expected} <- [
            {429, :rate_limit},
            {401, :authentication},
            {403, :quota},
            {529, :outage},
            {503, :outage},
            {500, :outage}
          ] do
        assert {:refused, %{reason: ^expected}} = Backend.classify_status(status),
               "HTTP #{status} did not classify as #{inspect(expected)}"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/status-refusal-left-work-failure"
    test "🔒 a status that is not a refusal is left to the work-failure path" do
      # 400 and 422 are the request being wrong, which IS a defect in what the
      # platform sent -- retrying it unchanged loops forever. Classifying it as
      # a refusal would hide a real bug behind an infinite retry.
      for status <- [200, 400, 404, 422] do
        assert Backend.classify_status(status) == :not_a_refusal,
               "HTTP #{status} classified as a provider refusal -- a malformed " <>
                 "request would be retried unchanged forever instead of surfacing"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Backend/403-quota-refusal-req-llm"
    test "🔒 403 is a quota refusal, which req_llm's own table calls non-retryable" do
      # ⚠️ A 403 reads "Forbidden - Insufficient permissions or quota
      # exceeded", and FR-007 names quota a refusal. Treating 403 as
      # non-retryable would report a quota exhaustion as a defect in the
      # generated work.
      assert {:refused, refusal} = Backend.classify_status(403)
      assert refusal.reason == :quota
      assert refusal.retriable?
    end
  end

  # Opaque to the compiler, so the FunctionClauseError above is a runtime
  # result rather than a type warning.
  defp nil_detail, do: Enum.find([1], &(&1 == :never))
end
