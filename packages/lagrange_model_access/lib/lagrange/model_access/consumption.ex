defmodule Lagrange.ModelAccess.Consumption do
  @moduledoc """
  What a model call consumed, read off the harness's events or the provider's
  reply and handed to `Lagrange.Metering` as plain unit records (`metering/FR-003`,
  `FR-026`, `FR-027`, `FR-030`, `FR-033`).

  Metering keeps the ledger; this module owns every reading that needs the
  agent runtime, the CLI wire or tracing.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Metering
  alias Lagrange.ModelAccess.Backend
  alias Lagrange.Metering.Workers.MeteringWriter
  alias Lagrange.ModelAccess.Cli.Events

  @delegated_source "delegated_cli"

  @doc """
  Records one delegated invocation's consumption durably, from the harness's
  own `events`. The one caller is
  `Lagrange.ModelAccess.Cli.Invoke.invoke_metered/5`.

  `outcome` is `:completed` when the driver returned the whole turn, or
  `{:interrupted, reason}` when it did not. It never changes what is read
  out of `events` (usage comes only from a terminal line, never a sum of the
  partial stream); it marks the resulting row or gap as a partial run.

  `injected` names the credential variables the launch carried. A run the
  harness reports as keyless is the platform's spend when the platform's
  OAuth token was among them (`metering/FR-030`).

  ## Never raises

  It runs inline in the process making the model call, after the work is
  done, so the whole body is rescued and a failure becomes a logged
  `:write_failed` gap. It enqueues `Lagrange.Metering.Workers.MeteringWriter`
  rather than writing, keeping database latency and outages off the call.
  Gaps are written inline; a refused gap write is logged.

  ## Outcomes

  A harness that reported failure still wrote its terminal `result` line, so
  a row is written, `:unmeterable` if the line had no readable usage. A
  harness that died before that line yields an `:unmeterable` row (funding
  readable from `system`/`init`) or a `:backend_silent` gap. Neither invents
  a number; this backend's measurement is `:self_reported` at best.

  ## Cost and funding

  An invocation has one `total_cost_usd`, so it rides on a single `:requests`
  row; token rows carry counts with no amount or currency, and `SUM(amount)`
  stays correct.

  Funding source is read from the harness's `system`/`init` line via
  `Cli.Events.funding_source/2`, never defaulted. With no established funder
  the unit becomes an `:unfunded_attribution` gap that still carries the
  tenant: an over-reported gap is correctable, missing consumption is not.
  """
  @spec record_delegated(map(), [map()], :completed | {:interrupted, term()}, [String.t()]) :: :ok
  def record_delegated(attribution, events, outcome, injected \\ []) do
    metadata = delegated_reading(attribution, events, outcome, injected)

    case delegated_attribution(metadata) do
      {:ok, attribution} -> meter_unless_terminated(metadata, attribution)
      :error -> enqueue_gap(metadata)
    end

    # Runs after metering, so a tracing fault costs a span attribute, never a
    # row.
    trace_invocation(metadata)
    :ok
  rescue
    error ->
      Logger.error("""
      metering: recording a delegated invocation raised; recording a gap instead.
      error: #{Exception.message(error)}
      #{Exception.format_stacktrace(__STACKTRACE__)}
      """)

      failure_gap(attribution, error)
  catch
    kind, reason ->
      Logger.error(
        "metering: recording a delegated invocation caught #{inspect(kind)}: " <>
          inspect(reason)
      )

      failure_gap(attribution, {kind, reason})
  end

  # What the harness's events say, read by `Lagrange.ModelAccess.Cli.Events` and
  # the harness seam; nothing here decides what a run consumed.
  defp delegated_reading(attribution, events, outcome, injected) do
    events = if is_list(events), do: events, else: []
    result = Wire.result(events)
    init = Wire.init(events)

    %{
      attribution: attribution,
      # `%{}` rather than `nil` with no terminal line: `extract_usage/1`
      # answers `:unmeterable` for it.
      result: Wire.raw(result || %{}),
      funding_source:
        Events.funding_source(Wire.raw(init || %{}), injected_as(attribution), injected),
      usage: unwrap_usage(Events.extract_usage(Wire.raw(result || %{}))),
      model_ref: Wire.model_ref(init, result),
      outcome: outcome
    }
  end

  defp unwrap_usage({:ok, usage}), do: usage
  defp unwrap_usage(:unmeterable), do: :unmeterable

  # On whose behalf an injected key is supplied: decides `:platform` vs
  # `:tenant` when the harness reports `apiKeySource: "ANTHROPIC_API_KEY"`.
  # A launch on a tenant's own key says so in its attribution; any other
  # launch is the operator's configuration.
  defp injected_as(%{injected_as: who}) when who in [:platform, :tenant], do: who
  defp injected_as(_attribution), do: configured_injected_as()

  defp configured_injected_as do
    Lagrange.Engine.Roles.Model
    |> Lagrange.Engine.Config.of()
    |> Keyword.get(:delegated_injected_as, :platform)
  end

  # The recording itself failed: record a `:write_failed` gap
  # (`MeteringWriter.gap/2` never raises) and let the call go on.
  defp failure_gap(attribution, error) do
    attribution = if is_map(attribution), do: attribution, else: %{}

    _ =
      MeteringWriter.gap(
        %{
          source: @delegated_source,
          tenant_ref: Map.get(attribution, :tenant_ref),
          run_ref: Map.get(attribution, :run_ref)
        },
        error
      )

    :ok
  end

  # Never `tenant_ref`, `run_ref` or the attribution map: a span sent to a
  # collector is out of reach of de-identification. A span joins its row
  # through the opaque `source_event_id`, set in `enqueue_delegated/2`.
  defp trace_invocation(metadata) do
    # A non-map result is already metered as a gap; do not raise here.
    result =
      case Map.get(metadata, :result) do
        %{} = result -> result
        _other -> %{}
      end

    %{
      "lagrange.backend_kind" => "delegated_cli",
      "lagrange.model_ref" => Map.get(metadata, :model_ref),
      "lagrange.outcome" => outcome_name(Map.get(metadata, :outcome, :completed)),
      "lagrange.harness.duration_ms" => result["duration_ms"],
      "lagrange.harness.duration_api_ms" => result["duration_api_ms"]
    }
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
    |> Lagrange.Tracing.set_attributes()
  end

  # The name only: an interruption's reason is whatever the driver put in it.
  defp outcome_name({:interrupted, _reason}), do: "interrupted"
  defp outcome_name(_completed), do: "completed"

  # --- the API kind ---------------------------------------------------------

  @api_source "api"

  @doc """
  Records one `:api` invocation's consumption from its `events`, call by
  call (`model-access/FR-050`, `FR-052`): each `assistant` line is one model
  call, recorded as a `:requests` row priced by `Lagrange.ModelAccess.Catalog`
  and a row per token kind, all `:platform_observed` and carrying the call's
  model and prompt version. A call abandoned in flight is an `:unmeterable`
  `:requests` row: it was sent and what it consumed is unknown.

  Funded by the organization when `attribution.injected_as` is `:tenant`, by
  the platform otherwise. Never raises.
  """
  @spec record_api(map(), [map()], :completed | {:interrupted, term()}) :: :ok
  def record_api(attribution, events, outcome) do
    raws = if is_list(events), do: Enum.map(events, &Wire.raw/1), else: []
    init = Enum.find(raws, %{}, &match?(%{"type" => "system", "subtype" => "init"}, &1))

    case delegated_attribution(%{attribution: attribution}) do
      {:ok, attribution} ->
        case {terminal_state(attribution[:run_ref]), outcome} do
          {{:terminated, state}, :completed} ->
            enqueue_terminal_run_gap(
              %{result: Enum.find(raws, &(&1["type"] == "result"))},
              attribution,
              state
            )

          _meterable ->
            enqueue_api(raws, init, attribution, outcome)
        end

      :error ->
        enqueue_gap(%{attribution: attribution})
    end

    :ok
  rescue
    error ->
      Logger.error("metering: recording an :api invocation raised: #{Exception.message(error)}")
      failure_gap(attribution, error)
  end

  defp enqueue_api(raws, init, attribution, outcome) do
    session_id = init["session_id"] || Ash.UUID.generate()

    base = %{
      source: @api_source,
      key_origin: :backend_reported,
      tenant_ref: attribution.tenant_ref,
      project_ref: attribution[:project_ref],
      run_ref: attribution[:run_ref],
      stage_ref: attribution[:stage_ref],
      call: attribution[:call] && to_string(attribution[:call]),
      backend_kind: Backend.recorded_as(:api),
      backend_ref: init["lagrange_provider"] || "anthropic",
      prompt_version: init["prompt_version"],
      funding_source:
        if(injected_as(attribution) == :tenant, do: :tenant_supplied, else: :platform_supplied),
      occurred_at: DateTime.utc_now()
    }

    raws
    |> Enum.filter(&(&1["type"] == "assistant" or &1["subtype"] == "api_call_abandoned"))
    |> Enum.with_index(1)
    |> Enum.each(fn {raw, n} -> enqueue_api_call(base, session_id, n, raw, outcome) end)
  end

  # `model-access/FR-070`: a model the catalog does not price is priced at
  # its highest list prices when the deployment sets no price of its own.
  defp price_detail(%{"cost_estimated" => true}),
    do:
      "estimated by the platform from the provider's token counts at the catalog's highest list prices"

  defp price_detail(_message),
    do: "priced by the platform from the provider's token counts at the catalog's list prices"

  defp enqueue_api_call(
         base,
         session_id,
         n,
         %{"type" => "assistant", "message" => message},
         _outcome
       ) do
    usage = message["usage"] || %{}
    identity = "#{session_id}:#{message["id"] || n}"
    base = Map.merge(base, %{model_ref: message["model"], measurement: :platform_observed})
    amount = if is_number(message["cost_usd"]), do: Decimal.from_float(message["cost_usd"] * 1.0)

    requests =
      Map.merge(base, %{
        unit: :requests,
        quantity: Decimal.new(1),
        amount: amount,
        currency: amount && "USD",
        measurement_detail: price_detail(message),
        source_event_id: "#{identity}:requests"
      })

    tokens =
      for {unit, key} <- [
            input_tokens: "input_tokens",
            output_tokens: "output_tokens",
            cached_input_tokens: "cache_read_input_tokens",
            cache_creation_tokens: "cache_creation_input_tokens"
          ],
          is_integer(usage[key]) do
        Map.merge(base, %{
          unit: unit,
          quantity: Decimal.new(usage[key]),
          source_event_id: "#{identity}:#{unit}"
        })
      end

    Metering.enqueue_units([requests | tokens])
  end

  defp enqueue_api_call(base, session_id, n, raw, outcome) do
    Metering.enqueue_unit(
      Map.merge(base, %{
        unit: :requests,
        quantity: nil,
        model_ref: raw["model"],
        measurement: :unmeterable,
        measurement_detail: unmeterable_detail(outcome),
        source_event_id: "#{session_id}:abandoned-#{n}:requests"
      })
    )
  end

  # --- one image generation's consumption ------------------------------

  @image_source "image_generation"
  @million Decimal.new(1_000_000)

  @doc """
  Records one image generation (`metering/FR-027`): a row per token kind
  with the provider's own counts, and a `:requests` row carrying the price
  in USD and in credits, computed from `model`'s prices and markup as they
  stand now. Keyed on the reply's `response_id`, so a replay is one record.

  Never raises: a failure becomes an `AccountingGap`.
  """
  @spec record_image(map(), map(), map()) :: :ok
  def record_image(attribution, reply, model) do
    {identity, key_origin} =
      case reply[:response_id] do
        id when is_binary(id) and id != "" -> {id, :backend_reported}
        _absent -> {Ash.UUID.generate(), :platform_synthesized}
      end

    usage = reply.usage
    {usd, credits} = image_price(usage, model)

    base = %{
      source: @image_source,
      key_origin: key_origin,
      tenant_ref: attribution.tenant_ref,
      project_ref: attribution[:project_ref],
      run_ref: attribution[:run_ref],
      stage_ref: attribution[:stage_ref],
      backend_kind: Backend.recorded_as(:image_generation),
      backend_ref: "gemini",
      funding_source: :platform_supplied,
      measurement: :platform_observed,
      model_ref: model.model,
      occurred_at: DateTime.utc_now()
    }

    requests =
      Map.merge(base, %{
        unit: :requests,
        quantity: Decimal.new(1),
        amount: usd,
        currency: "USD",
        credits: credits,
        measurement_detail: image_detail(usage, model),
        source_event_id: "#{identity}:requests"
      })

    tokens =
      for {unit, quantity} <- [
            input_tokens: usage.input,
            output_tokens: usage.text,
            reasoning_tokens: usage.thoughts,
            image_output_tokens: usage.image
          ] do
        Map.merge(base, %{
          unit: unit,
          quantity: Decimal.new(quantity),
          source_event_id: "#{identity}:#{unit}"
        })
      end

    Metering.enqueue_units([requests | tokens])
  rescue
    error ->
      Logger.error("metering: recording an image generation raised: #{Exception.message(error)}")

      _ =
        MeteringWriter.gap(
          %{
            source: @image_source,
            tenant_ref: attribution[:tenant_ref],
            run_ref: attribution[:run_ref]
          },
          error
        )

      :ok
  end

  @doc """
  Records one ended media job (`metering/FR-027`, `model-access/FR-049`): a
  `:requests` row under `<modality>_generation`, priced `usd`, with the
  provider's own count in its detail. Keyed on the job, so a replay is one
  record. Never raises: a failure becomes an `AccountingGap`.
  """
  @spec record_media(map(), Decimal.t(), LagrangeMedia.Cost.t()) :: :ok
  def record_media(job, usd, %LagrangeMedia.Cost{unit: unit, count: count}) do
    Metering.enqueue_unit(%{
      source: "#{job.modality}_generation",
      key_origin: :platform_synthesized,
      tenant_ref: to_string(job.tenant_id),
      project_ref: job.project_id && to_string(job.project_id),
      run_ref: job.run_id && to_string(job.run_id),
      stage_ref: job.stage,
      backend_kind: :platform_tool,
      backend_ref: job.provider,
      funding_source: :platform_supplied,
      measurement: :platform_observed,
      measurement_detail: "#{count} #{unit}",
      occurred_at: DateTime.utc_now(),
      unit: :requests,
      quantity: Decimal.new(1),
      amount: usd,
      currency: "USD",
      source_event_id: "#{job.id}:requests"
    })

    :ok
  rescue
    error ->
      Logger.error("metering: recording a media job raised: #{Exception.message(error)}")

      _ =
        MeteringWriter.gap(
          %{source: "#{job.modality}_generation", tenant_ref: to_string(job.tenant_id)},
          error
        )

      :ok
  end

  @doc """
  An image generation's price: `{usd, credits}`, USD rounded half-up to 6
  places and credits to 4.
  """
  @spec image_price(map(), map()) :: {Decimal.t(), Decimal.t()}
  def image_price(usage, model) do
    usd =
      [
        {usage.input, model.input_usd_per_mtok},
        {usage.text + usage.thoughts, model.output_text_usd_per_mtok},
        {usage.image, model.output_image_usd_per_mtok}
      ]
      |> Enum.reduce(Decimal.new(0), fn {tokens, price}, sum ->
        Decimal.add(sum, Decimal.mult(tokens, price))
      end)
      |> Decimal.div(@million)
      |> Decimal.mult(model.markup)
      |> Decimal.round(6, :half_up)

    credits =
      usd |> Decimal.div(Lagrange.Tenancy.Plans.usd_per_credit()) |> Decimal.round(4, :half_up)

    {usd, credits}
  end

  defp image_detail(usage, model) do
    "priced by the platform from the provider's token counts at #{model.model} " <>
      "version #{model.version} (markup #{model.markup})" <>
      if(usage.by_modality?,
        do: "",
        else: "; the reply gave no per-modality counts, so all output is priced as image"
      )
  end

  # --- consumption for a run that already ended ------------------------------

  # Second line of defence behind `Lagrange.Engine.Changes.ReapInvocation`: it
  # catches a process already emitting when its run terminated. A turn the
  # platform interrupted is the run's own last spend (`metering/FR-033`); only
  # a turn that completed after its run ended is not billed to it.
  defp meter_unless_terminated(metadata, attribution) do
    case {terminal_state(attribution[:run_ref]), Map.get(metadata, :outcome, :completed)} do
      {{:terminated, _state}, {:interrupted, _reason}} ->
        enqueue_delegated(metadata, attribution)

      {{:terminated, state}, _completed} ->
        enqueue_terminal_run_gap(metadata, attribution, state)

      {:live, _outcome} ->
        enqueue_delegated(metadata, attribution)
    end
  end

  # `Lagrange.Engine.Run` is resolved at run time: the ledger must work with
  # the agent runtime absent. One read per invocation.
  defp terminal_state(run_ref) when is_binary(run_ref) and run_ref != "" do
    case Ash.get(Lagrange.Engine.Run, run_ref, authorize?: false) do
      {:ok, %{state: state}} ->
        if state in Lagrange.Engine.Run.terminal_states(),
          do: {:terminated, state},
          else: :live

      # Unreadable counts as live: an over-reported row is struck by hand, a
      # withheld unit is recorded nowhere.
      _unreadable ->
        :live
    end
  end

  defp terminal_state(_absent), do: :live

  # --- the delegated backend ----------------------------------

  defp delegated_attribution(%{attribution: %{tenant_ref: tenant_ref} = attribution})
       when is_binary(tenant_ref) and tenant_ref != "" do
    {:ok, attribution}
  end

  defp delegated_attribution(_metadata), do: :error

  defp enqueue_delegated(metadata, attribution) do
    outcome = Map.get(metadata, :outcome, :completed)

    case delegated_funding_source(Map.get(metadata, :funding_source)) do
      {:ok, funding_source} ->
        {identity, key_origin} = delegated_identity(metadata)

        Lagrange.Tracing.set_attributes(%{
          "lagrange.source_event_id" => "#{identity}:requests",
          "lagrange.funding_source" => to_string(funding_source)
        })

        base = %{
          source: @delegated_source,
          key_origin: key_origin,
          tenant_ref: attribution.tenant_ref,
          run_ref: attribution[:run_ref],
          # `metering/FR-026`: the stage and call travel as fields, never
          # parsed back out of `interaction_ref`.
          stage_ref: attribution[:stage_ref],
          call: attribution[:call] && to_string(attribution[:call]),
          backend_kind: Backend.recorded_as(:delegated_cli),
          funding_source: funding_source,
          model_ref: Map.get(metadata, :model_ref),
          backend_ref: @delegated_source,
          occurred_at: DateTime.utc_now()
        }

        enqueue_delegated_units(base, identity, Map.get(metadata, :usage), outcome)

      # Completed with no funder: `:unfunded_attribution`. Interrupted, usually
      # reporting nothing: `:backend_silent`.
      :error ->
        case outcome do
          {:interrupted, reason} -> enqueue_interrupted_gap(attribution, reason)
          _completed -> enqueue_unfunded_gap(attribution, @delegated_source)
        end
    end
  end

  # CLI vocabulary onto the ledger's closed set. `:unknown` has no member, so
  # it becomes a gap.
  defp delegated_funding_source(:platform), do: {:ok, :platform_supplied}
  defp delegated_funding_source(:tenant), do: {:ok, :tenant_supplied}
  # `apiKeySource: "none"`: the host authenticated by subscription and spent
  # its quota.
  defp delegated_funding_source(:unfunded), do: {:ok, :subscription_supplied}
  defp delegated_funding_source(:harness_supplied), do: {:ok, :harness_supplied}
  defp delegated_funding_source(_other), do: :error

  # With the harness's `(session_id, uuid)` the identity is `:backend_reported`
  # and collapses backend duplicates; without it the platform mints a nonce
  # and records `:platform_synthesized`.
  defp delegated_identity(metadata) do
    case Events.idempotency_key(Map.get(metadata, :result) || %{}) do
      {:ok, %{session_id: session_id, result_uuid: result_uuid}} ->
        {"#{session_id}:#{result_uuid}", :backend_reported}

      :unidentifiable ->
        {Ash.UUID.generate(), :platform_synthesized}
    end
  end

  # Unreadable usage must not read as zero cost: `quantity: nil` with
  # `measurement: :unmeterable` is the pair `ConsumptionRecord` validates.
  defp enqueue_delegated_units(base, identity, :unmeterable, outcome) do
    Metering.enqueue_unit(
      Map.merge(base, %{
        unit: :requests,
        quantity: nil,
        measurement: :unmeterable,
        measurement_detail: unmeterable_detail(outcome),
        source_event_id: "#{identity}:requests"
      })
    )
  end

  defp enqueue_delegated_units(base, identity, usage, outcome) when is_map(usage) do
    # The invocation itself, carrying the whole call's price (see the doc).
    requests =
      Map.merge(base, %{
        unit: :requests,
        quantity: Decimal.new(1),
        measurement: usage[:measurement] || :self_reported,
        measurement_detail: measured_detail(outcome),
        amount: delegated_amount(usage),
        currency: delegated_currency(usage),
        source_event_id: "#{identity}:requests"
      })

    tokens =
      for {unit, quantity} <- delegated_token_units(usage) do
        Map.merge(base, %{
          unit: unit,
          quantity: Decimal.new(quantity),
          measurement: usage[:measurement] || :self_reported,
          source_event_id: "#{identity}:#{unit}"
        })
      end

    Metering.enqueue_units([requests | tokens])
  end

  defp enqueue_delegated_units(base, identity, _usage, outcome),
    do: enqueue_delegated_units(base, identity, :unmeterable, outcome)

  # A partial run's record must not read as a complete one; the detail
  # carries the distinction `measurement` cannot.
  defp unmeterable_detail(:completed) do
    "the harness reported no readable usage on its terminal event; the " <>
      "invocation happened and what it consumed is unknown (015-FR-028)"
  end

  defp unmeterable_detail({:interrupted, {:halted, reason}}) do
    "the platform ended the invocation at the caller's goal (" <>
      interruption_reason(reason) <>
      ") and no terminal accounting line was read within the grace, so the " <>
      "invocation happened and what it consumed is unknown (015-FR-026, FR-028)"
  end

  defp unmeterable_detail({:interrupted, reason}) do
    "the invocation did not complete -- the driver reported " <>
      interruption_reason(reason) <>
      " and no terminal accounting line was read, so the invocation happened " <>
      "and what it consumed is unknown (015-FR-026, FR-028)"
  end

  defp unmeterable_detail(_outcome), do: unmeterable_detail(:completed)

  @self_reported_detail "self-reported by the agent harness: `total_cost_usd` is its own " <>
                          "client-side estimate, not an observed provider charge (015-FR-027)"

  # Interrupted with usage: the harness's final totals, but the row still says
  # the invocation did not complete.
  defp measured_detail({:interrupted, {:halted, reason}}) do
    @self_reported_detail <>
      " The platform ended the invocation at the caller's goal (" <>
      interruption_reason(reason) <> "); the figures are the harness's own final totals"
  end

  defp measured_detail({:interrupted, reason}) do
    @self_reported_detail <>
      " ⚠️ the invocation did not complete -- the driver reported " <>
      interruption_reason(reason) <>
      " after the harness wrote this line (015-FR-026)"
  end

  defp measured_detail(_outcome), do: @self_reported_detail

  # `inspect/2`, not interpolation: the reason is any term and this must
  # never raise. Bounded, but wide enough to keep the driver's `tail`, the
  # only record of what the child printed.
  defp interruption_reason(reason) do
    reason
    |> inspect(limit: 50, printable_limit: 4096, structs: false)
    |> String.slice(0, 8192)
  end

  # `Lagrange.ModelAccess.Usage`'s field names, mapped onto `ConsumptionRecord`'s
  # closed unit set. Cache-read and cache-creation stay separate (own rates).
  # A present zero is kept: a measured zero differs from an absence.
  defp delegated_token_units(usage) do
    [
      {:input_tokens, usage[:input_tokens]},
      {:output_tokens, usage[:output_tokens]},
      {:cache_creation_tokens, usage[:cache_creation_input_tokens]},
      {:cached_input_tokens, usage[:cache_read_input_tokens]}
    ]
    |> Enum.filter(fn {_unit, quantity} -> is_integer(quantity) end)
  end

  defp delegated_amount(%{total_cost_usd: cost}) when is_float(cost), do: Decimal.from_float(cost)
  defp delegated_amount(%{total_cost_usd: cost}) when is_integer(cost), do: Decimal.new(cost)
  defp delegated_amount(_usage), do: nil

  # Paired with the amount rather than defaulted: a currency on a row with no
  # amount asserts a price nobody quoted.
  defp delegated_currency(usage) do
    if delegated_amount(usage), do: "USD"
  end

  # Attributable but with an unknown funder, which the column cannot hold.
  # Every caller passes its own `source`; stored gaps may carry
  # `source: "direct_api"`, which nothing writes.
  defp enqueue_unfunded_gap(attribution, source) do
    Logger.warning(
      "[metering/FR-003] a model call carried attribution but no established funding " <>
        "source; recording an accounting gap rather than defaulting the column. " <>
        "source: #{source} tenant: #{inspect(attribution.tenant_ref)} " <>
        "run: #{inspect(attribution[:run_ref])}"
    )

    Metering.record_gap(%{
      source: source,
      tenant_ref: attribution.tenant_ref,
      run_ref: attribution[:run_ref],
      reason: :unfunded_attribution,
      reason_detail:
        "attribution carried no funding source, so the credential's origin could not " <>
          "be established; the row was withheld rather than recorded as " <>
          "platform-funded (metering/FR-003, 015-FR-032)",
      occurred_at: DateTime.utc_now()
    })
  end

  # The invocation (probably) happened and its consumption is unknown. An
  # over-reported gap is struck by hand; an unrecorded invocation is lost.
  # The driver's reason rides in `reason_detail`.
  defp enqueue_interrupted_gap(attribution, reason) do
    Logger.warning(
      "[015 FR-026] a delegated invocation ended without a terminal accounting line; " <>
        "recording an accounting gap rather than nothing. " <>
        "reason: #{interruption_reason(reason)} " <>
        "tenant: #{inspect(attribution.tenant_ref)} run: #{inspect(attribution[:run_ref])}"
    )

    Metering.record_gap(%{
      source: @delegated_source,
      tenant_ref: attribution.tenant_ref,
      run_ref: attribution[:run_ref],
      reason: :backend_silent,
      reason_detail:
        "the invocation did not complete and reported no usage: the driver returned " <>
          interruption_reason(reason) <>
          ". The invocation happened and what it consumed is unknown; it is recorded " <>
          "as a gap rather than left absent, because an unrecorded invocation cannot " <>
          "be corrected from (015-FR-026, FR-021)",
      occurred_at: DateTime.utc_now()
    })
  end

  # A real, funded unit for a run that already ended. A terminated run accepts
  # nothing further: billing it would hide an invocation that outlived its
  # run. Recorded with the harness's identity so it can be settled by hand.
  defp enqueue_terminal_run_gap(metadata, attribution, state) do
    {identity, _key_origin} = delegated_identity(metadata)

    Logger.warning(
      "[fix-stage-dispatch-and-terminal-honesty] consumption arrived for a run already " <>
        "in #{inspect(state)}; recording an accounting gap rather than billing it. " <>
        "tenant: #{inspect(attribution.tenant_ref)} run: #{inspect(attribution[:run_ref])}"
    )

    Metering.record_gap(%{
      source: @delegated_source,
      source_event_id: identity,
      tenant_ref: attribution.tenant_ref,
      run_ref: attribution[:run_ref],
      reason: :terminal_run_attribution,
      reason_detail:
        "the invocation reported consumption for a run already in " <>
          "#{inspect(state)}; it is recorded as a gap rather than billed, because a " <>
          "run that spends after its terminal event is an invocation that outlived " <>
          "it and a row would hide that. The harness's own identity is carried so " <>
          "the amount can be settled by hand",
      occurred_at: DateTime.utc_now()
    })
  end

  # Reached only from `record_delegated/3`, for a delegated invocation whose
  # attribution carries no usable `tenant_ref`.
  defp enqueue_gap(metadata) do
    Logger.warning(
      "[015 FR-022] a delegated invocation produced no usable attribution; recording " <>
        "an accounting gap. attribution: " <> inspect(Map.get(metadata, :attribution))
    )

    Metering.record_gap(%{
      source: @delegated_source,
      reason: :unidentifiable_unit,
      reason_detail:
        "the delegated invocation carried no tenant reference on its telemetry " <>
          "metadata, so the consumption could not be attributed to anyone; the row " <>
          "was withheld rather than assigned to a guess (015-FR-022)",
      occurred_at: DateTime.utc_now()
    })
  end
end
