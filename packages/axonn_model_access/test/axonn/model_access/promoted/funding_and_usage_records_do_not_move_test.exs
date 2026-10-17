# day its change is archived, and nothing else in the daily suite grades this
# behaviour, so the file itself is the promotion target.

defmodule Contract.FundingAndUsageRecordsDoNotMoveTest do
  @moduledoc """
  S3 — `model-access/move-what-is-not-the-cli-out-of-the-cli/S3`.

  > Funding attribution and usage accounting produce byte-identical records
  > before and after the vocabulary moves out of the adapter.

  ## How the "before" was obtained

  ⚠️ Not from memory, and not from reading the diff. `main`'s copy of the
  parser was extracted with `git show`, compiled under a second module name, and
  run **side by side** with the moved one over a 57-case corpus:

      funding_source/2:   20 cases, 0 mismatches
      extract_usage/1:    13 cases, 0 mismatches
      idempotency_key/2:  24 cases, 0 mismatches

  MEASURED 2026-09-04 against `main` at `c84d3e5c`. That differential is the
  real evidence; it cannot be kept as a test, because it needs `main`'s source
  on disk and would rot the moment `main` moves. So its **answers** are
  transcribed here as literals. From now on this file is the "before": an edit
  that changes any of these values is a behaviour change, whatever it was meant
  to be.

  ## ⚠️ Two of these literals are wrong, and are pinned anyway

  This is a move, not a rewrite. Two answers below are arguably defects:

    * a `usage` map with `"input_tokens" => nil` produces
      `input_tokens: nil`, not `0` -- `Map.get/3`'s default only fires for an
      *absent* key, and a present nil passes straight through into a record
      whose type says `non_neg_integer()`;
    * `"input_tokens" => "12"` is not a reading at all, so a run that reported
      its tokens as strings is recorded `:unmeterable`.

  Both are `main`'s behaviour. Fixing either here would put a move and a
  behaviour change in one diff, which is unreviewable -- the reviewer cannot
  tell which line was the move. They are pinned so that the fix, when it comes,
  is a visible edit to this file with its own reasoning rather than a silent
  side effect of a rename.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "model-access/move-what-is-not-the-cli-out-of-the-cli/S3"

  alias Axonn.ModelAccess.Cli.Events, as: Events
  alias Axonn.ModelAccess.Funding
  alias Axonn.ModelAccess.InvocationIdentity
  alias Axonn.ModelAccess.Usage

  defp init(source), do: %{"type" => "system", "subtype" => "init", "apiKeySource" => source}
  defp result(fields), do: Map.merge(%{"type" => "result"}, fields)

  describe "funding attribution is unchanged" do
    test "every apiKeySource answers exactly what it answered before the move" do
      # ⚠️ `"none"` is the one that matters. It is a present, non-nil string
      # MEANING no key was used, and reading it as "the harness had a
      # credential" bills a tenant for a subscription run.
      assert Events.funding_source(init("ANTHROPIC_API_KEY"), :platform) == :platform
      assert Events.funding_source(init("ANTHROPIC_API_KEY"), :tenant) == :tenant
      assert Events.funding_source(init("none"), :platform) == :unfunded
      assert Events.funding_source(init("none"), :tenant) == :unfunded
      assert Events.funding_source(init("ANTHROPIC_AUTH_TOKEN"), :platform) == :harness_supplied
      assert Events.funding_source(init("/login managed key"), :tenant) == :harness_supplied
      assert Events.funding_source(init(""), :platform) == :harness_supplied
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/non-string-or-absent-apikeysource"
    test "a non-string or absent apiKeySource is unknown, not a plausible value" do
      assert Events.funding_source(init(123), :platform) == :unknown
      assert Events.funding_source(init(%{"nested" => true}), :tenant) == :unknown

      assert Events.funding_source(%{"type" => "system", "subtype" => "init"}, :platform) ==
               :unknown
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/non-init-event-is-unknown"
    test "a non-init event is unknown, whatever it carries" do
      # ⚠️ Including one that carries an apiKeySource. Only the init line
      # reports the channel; reading it off anything else is reading a field
      # that means something different.
      assert Events.funding_source(%{"type" => "result"}, :platform) == :unknown

      assert Events.funding_source(
               %{"type" => "system", "subtype" => "other", "apiKeySource" => "ANTHROPIC_API_KEY"},
               :tenant
             ) == :unknown

      assert Events.funding_source(%{}, :platform) == :unknown
    end

    @tag subject: "Axonn.ModelAccess.Funding/every-answer-is-member-of"
    test "every answer is a member of the model-access vocabulary" do
      # The move's whole claim: these terms are now defined outside the adapter,
      # and the adapter answers in them. A sixth answer would mean the two have
      # drifted apart.
      answers =
        for source <- ["ANTHROPIC_API_KEY", "none", "other", "", 123],
            injected <- [:platform, :tenant],
            uniq: true,
            do: Events.funding_source(init(source), injected)

      assert Enum.all?(answers, &Funding.source?/1),
             "the adapter answered outside Funding.sources/0: #{inspect(answers -- Funding.sources())}"
    end
  end

  describe "usage accounting is unchanged" do
    @tag subject: "Axonn.ModelAccess.Cli.Events/full-reading-is-byte-identical"
    test "a full reading is byte-identical to what main produced" do
      assert Events.extract_usage(
               result(%{
                 "usage" => %{
                   "input_tokens" => 12,
                   "output_tokens" => 34,
                   "cache_creation_input_tokens" => 56,
                   "cache_read_input_tokens" => 78,
                   "service_tier" => "standard"
                 },
                 "total_cost_usd" => 1.25
               })
             ) ==
               {:ok,
                %{
                  measurement: :self_reported,
                  input_tokens: 12,
                  output_tokens: 34,
                  cache_creation_input_tokens: 56,
                  cache_read_input_tokens: 78,
                  total_cost_usd: 1.25
                }}
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/one-present-field-is-reading"
    test "one present field is a reading; the rest default to zero" do
      assert Events.extract_usage(
               result(%{"usage" => %{"output_tokens" => 5}, "total_cost_usd" => 0.0031})
             ) ==
               {:ok,
                %{
                  measurement: :self_reported,
                  input_tokens: 0,
                  output_tokens: 5,
                  cache_creation_input_tokens: 0,
                  cache_read_input_tokens: 0,
                  total_cost_usd: 0.0031
                }}
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/measured-zero-is-reading-and"
    test "a measured zero is a reading, and is not :unmeterable" do
      # The distinction the vocabulary exists for. `input_tokens: 0` is a run
      # that consumed nothing; `:unmeterable` is a run we could not read.
      assert {:ok, %{input_tokens: 0}} =
               Events.extract_usage(result(%{"usage" => %{"input_tokens" => 0}}))

      assert {:ok, %{cache_read_input_tokens: 0}} =
               Events.extract_usage(
                 result(%{"usage" => %{"cache_read_input_tokens" => 0}, "total_cost_usd" => nil})
               )
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/nothing-usable-is-unmeterable-never"
    test "nothing usable is :unmeterable, never a zero-cost run" do
      assert Events.extract_usage(result(%{})) == :unmeterable
      assert Events.extract_usage(result(%{"usage" => %{}})) == :unmeterable

      assert Events.extract_usage(result(%{"usage" => %{"service_tier" => "standard"}})) ==
               :unmeterable

      assert Events.extract_usage(result(%{"usage" => "not a map"})) == :unmeterable

      assert Events.extract_usage(result(%{"modelUsage" => %{"claude" => %{"inputTokens" => 9}}})) ==
               :unmeterable
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/non-result-event-is-unmeterable"
    test "a non-result event is :unmeterable even when it carries usage" do
      assert Events.extract_usage(%{"type" => "assistant", "usage" => %{"input_tokens" => 5}}) ==
               :unmeterable

      assert Events.extract_usage(%{}) == :unmeterable
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/main-two-oddities-pinned-rather"
    test "⚠️ main's two oddities, pinned rather than fixed" do
      # A PRESENT nil is not an absent key, so Map.get/3's default never fires.
      assert Events.extract_usage(
               result(%{"usage" => %{"input_tokens" => nil, "output_tokens" => 3}})
             ) ==
               {:ok,
                %{
                  measurement: :self_reported,
                  input_tokens: nil,
                  output_tokens: 3,
                  cache_creation_input_tokens: 0,
                  cache_read_input_tokens: 0,
                  total_cost_usd: nil
                }}

      # A string count is not a count, so the whole reading is refused.
      assert Events.extract_usage(result(%{"usage" => %{"input_tokens" => "12"}})) == :unmeterable
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/measurement-is-never-raised-above"
    test "the measurement is never raised above :self_reported" do
      # Total_cost_usd is the harness's own estimate. No input can
      # make the delegated path claim the platform observed the billing.
      readings =
        for tokens <- [%{"input_tokens" => 1}, %{"output_tokens" => 0}],
            cost <- [nil, 0.0, 99.0],
            do: Events.extract_usage(result(%{"usage" => tokens, "total_cost_usd" => cost}))

      assert Enum.all?(readings, &match?({:ok, %{measurement: :self_reported}}, &1))
      refute :platform_observed in Enum.map(readings, fn {:ok, u} -> u.measurement end)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/every-reading-carries-exactly-vocabulary"
    test "every reading carries exactly the vocabulary's fields" do
      {:ok, usage} = Events.extract_usage(result(%{"usage" => %{"input_tokens" => 1}}))

      assert Map.keys(usage) |> Enum.sort() ==
               Enum.sort([:measurement, :total_cost_usd | Usage.token_fields()])
    end
  end

  describe "invocation identity is unchanged" do
    @tag subject: "Axonn.ModelAccess.Cli.Events/both-halves-present-no-preset"
    test "both halves present, no preset, is a platform-synthesized correlation" do
      assert Events.idempotency_key(%{"type" => "result", "session_id" => "s-1", "uuid" => "u-1"}) ==
               {:ok, %{session_id: "s-1", result_uuid: "u-1", key_origin: :platform_synthesized}}
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/preset-that-matches-observed-session"
    test "a preset that matches the observed session is recorded as preset" do
      assert Events.idempotency_key(
               %{"type" => "result", "session_id" => "s-1", "uuid" => "u-1"},
               session_id: "s-1"
             ) == {:ok, %{session_id: "s-1", result_uuid: "u-1", key_origin: :preset}}

      # ⚠️ Compared as strings: an atom preset that renders to the same session
      # id still matches, which is main's behaviour and is load-bearing for
      # callers that hold the id as an atom.
      assert Events.idempotency_key(
               %{"type" => "result", "session_id" => "s_1", "uuid" => "u-1"},
               session_id: :s_1
             ) == {:ok, %{session_id: "s_1", result_uuid: "u-1", key_origin: :preset}}
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/preset-that-disagrees-with-observed"
    test "a preset that disagrees with the observed session does not win" do
      assert Events.idempotency_key(
               %{"type" => "result", "session_id" => "s-1", "uuid" => "u-1"},
               session_id: "other"
             ) ==
               {:ok, %{session_id: "s-1", result_uuid: "u-1", key_origin: :platform_synthesized}}
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/either-half-missing-is-unidentifiable"
    test "either half missing is :unidentifiable, never half a key" do
      assert Events.idempotency_key(%{"type" => "result", "session_id" => "s-1"}) ==
               :unidentifiable

      assert Events.idempotency_key(%{"type" => "result", "uuid" => "u-1"}) == :unidentifiable
      assert Events.idempotency_key(%{"type" => "result"}) == :unidentifiable
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/non-result-event-is-unidentifiable"
    test "a non-result event is :unidentifiable even carrying both halves" do
      assert Events.idempotency_key(%{
               "type" => "assistant",
               "session_id" => "s-1",
               "uuid" => "u-1"
             }) ==
               :unidentifiable

      assert Events.idempotency_key(%{}) == :unidentifiable
    end

    @tag subject: "Axonn.ModelAccess.Backend/every-key-origin-is-member"
    test "every key_origin is a member of the model-access vocabulary" do
      {:ok, %{key_origin: origin}} =
        Events.idempotency_key(%{"type" => "result", "session_id" => "s", "uuid" => "u"})

      assert origin in InvocationIdentity.origins()
    end
  end

  describe "the terms are available with no adapter configured" do
    # Spec delta, second requirement, scenario 2. The point of moving the
    # vocabulary: a reader can ask what the terms ARE without an adapter, a
    # config key, or a running CLI.
    setup do
      previous = Application.get_env(:axonn_model_access, Axonn.ModelAccess.Backend.DelegatedCli)
      Application.delete_env(:axonn_model_access, Axonn.ModelAccess.Backend.DelegatedCli)

      on_exit(fn ->
        if previous,
          do:
            Application.put_env(
              :axonn_model_access,
              Axonn.ModelAccess.Backend.DelegatedCli,
              previous
            ),
          else:
            Application.delete_env(:axonn_model_access, Axonn.ModelAccess.Backend.DelegatedCli)
      end)

      :ok
    end

    @tag subject: "Axonn.ModelAccess.Funding/funding-vocabulary-answers-with-no"
    test "the funding vocabulary answers with no adapter configured" do
      assert Funding.sources() == [:platform, :tenant, :harness_supplied, :unfunded, :unknown]
      assert Funding.injectable_sources() == [:platform, :tenant]
      assert Funding.unknown() == :unknown
      refute Funding.source?(:invoiced)
    end

    @tag subject: "Axonn.ModelAccess.Usage/usage-vocabulary-answers-with-no"
    test "the usage vocabulary answers with no adapter configured" do
      assert Usage.token_fields() == [
               :input_tokens,
               :output_tokens,
               :cache_creation_input_tokens,
               :cache_read_input_tokens
             ]

      assert Usage.measurements() == [:platform_observed, :self_reported]
      assert Usage.unmeterable() == :unmeterable
      refute Usage.reading?(:unmeterable)
      assert Usage.reading?(%{measurement: :self_reported})
    end

    @tag subject: "Axonn.ModelAccess.InvocationIdentity/identity-vocabulary-answers-with-no"
    test "the identity vocabulary answers with no adapter configured" do
      assert InvocationIdentity.origins() == [:preset, :platform_synthesized, :backend_reported]
      assert InvocationIdentity.unidentifiable() == :unidentifiable
      refute InvocationIdentity.identified?(:unidentifiable)
    end

    @tag subject: "Axonn.ModelAccess.InvocationIdentity/vocabulary-modules-do-not-reach"
    test "the vocabulary modules do not reach into the adapter at all" do
      # ⚠️ The load-bearing half of "available with no adapter configured".
      # Every previous assertion in this block would also pass if these modules
      # called the adapter and the adapter happened to answer from a default.
      for module <- [Funding, Usage, InvocationIdentity] do
        {:ok, chunk} = :beam_lib.chunks(:code.which(module), [:imports])
        {^module, [imports: imports]} = chunk
        called = imports |> Enum.map(fn {m, _f, _a} -> m end) |> Enum.uniq()

        refute Axonn.ModelAccess.Backend.DelegatedCli in called,
               "#{inspect(module)} calls the adapter, so its terms are not adapter-free"

        refute Events in called,
               "#{inspect(module)} calls the event parser, so the definition still depends on the observation"

        refute Application in called,
               "#{inspect(module)} reads config, so its terms depend on a configured adapter"
      end
    end
  end
end
