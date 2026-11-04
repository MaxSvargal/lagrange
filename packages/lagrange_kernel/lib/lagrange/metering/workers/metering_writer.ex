defmodule Lagrange.Metering.Workers.MeteringWriter do
  @moduledoc """
  Writes one consumption unit durably, off the model call's process so a
  database outage never fails the call.

  At-least-once: Oban may run a unit more than once, and `ConsumptionRecord`'s
  upsert on `(source, source_event_id)` collapses replays. Over-reporting is
  correctable; under-reporting is not even detectable.

  On the final attempt a failure writes an `AccountingGap`, the sole
  detection mechanism for an under-recorded account, instead of vanishing.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :metering_write, max_attempts: 5

  require Logger

  alias Lagrange.Metering

  @doc """
  Every telemetry event this module emits, so observers can attach without
  duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events, do: [[:lagrange, :metering, :late_rereported], [:lagrange, :metering, :priced]]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args, attempt: attempt, max_attempts: max_attempts}) do
    attrs = decode(args)

    case Metering.record_consumption(attrs, authorize?: false) do
      {:ok, record} ->
        _ = note_late_rereport(record, attrs)
        _ = note_priced(record)
        :ok

      {:error, error} ->
        handle_failure(attrs, error, attempt, max_attempts)
    end
  rescue
    error ->
      # A malformed payload cannot be fixed by retrying, so it goes straight
      # to a gap.
      args |> decode_safely() |> gap(error) |> settled(error)
  end

  # Last attempt: the unit is not going to land, so record that it did not.
  defp handle_failure(attrs, error, attempt, max_attempts) when attempt >= max_attempts do
    attrs |> gap(error) |> settled(error)
  end

  defp handle_failure(_attrs, error, _attempt, _max_attempts) do
    {:error, error}
  end

  # A recorded gap completes the job; it is the durable artifact. With no gap
  # either, the job is cancelled so Oban keeps its arguments as evidence.
  defp settled({:ok, _gap}, _error), do: :ok
  defp settled(:error, error), do: {:cancel, {:consumption_lost, describe(error)}}

  # A re-report outside the deduplication window returns `{:ok, record}` with
  # the stored quantity unchanged; this makes it visible. Not a gap or an
  # error: it signals a replaying backend or a stalled queue.
  defp note_late_rereport(record, attrs) do
    if Metering.late_rereport?(record) do
      :telemetry.execute(
        [:lagrange, :metering, :late_rereported],
        %{window_ms: Metering.Bounds.deduplication_window_ms()},
        %{
          source: attrs[:source],
          source_event_id: attrs[:source_event_id],
          tenant_ref: attrs[:tenant_ref]
        }
      )

      Logger.warning("""
      [015 FR-025c] consumption re-reported outside the deduplication window.
      The stored record is unchanged and the account stands; the re-reported
      quantity was NOT added.
      source: #{attrs[:source]} / #{attrs[:source_event_id]}
      tenant: #{attrs[:tenant_ref]}
      """)
    end

    :ok
  end

  defp note_priced(%{amount: %Decimal{} = amount, stage_ref: stage_ref} = record)
       when is_binary(stage_ref) do
    if Map.get(record.__metadata__, :upsert_action) != :update do
      :telemetry.execute(
        [:lagrange, :metering, :priced],
        %{usd: Decimal.to_float(amount)},
        %{stage_ref: stage_ref, run_ref: record.run_ref, model_ref: record.model_ref}
      )
    end

    :ok
  end

  defp note_priced(_record), do: :ok

  @doc """
  Records that a consumption unit could not be written, as an `AccountingGap`.

  Public because enqueueing can fail too; both sides of the queue record the
  same `:write_failed` fact. The gap carries the unit's `run_ref`
  (`metering/FR-032`). A unit with no tenant is recorded as
  `:unidentifiable_unit`.

  Never raises: a failure here goes to the log, and it returns `:error`.
  """
  @spec gap(map(), term()) :: {:ok, struct()} | :error
  def gap(attrs, error) do
    %{
      source: attrs[:source] || "unknown",
      source_event_id: attrs[:source_event_id],
      tenant_ref: attrs[:tenant_ref],
      run_ref: gap_run_ref(attrs[:run_ref]),
      reason: gap_reason(attrs[:tenant_ref]),
      reason_detail: describe(error),
      occurred_at: attrs[:occurred_at] || DateTime.utc_now()
    }
    |> Metering.record_accounting_gap(authorize?: false)
    |> case do
      {:ok, gap} -> {:ok, gap}
      {:error, gap_error} -> lost(attrs, error, gap_error)
    end
  rescue
    gap_error -> lost(attrs, error, gap_error)
  end

  # A run reference the column cannot hold is dropped, not allowed to cost the
  # gap that records the loss.
  defp gap_run_ref(run_ref) when is_binary(run_ref), do: run_ref
  defp gap_run_ref(_other), do: nil

  defp gap_reason(nil), do: :unidentifiable_unit
  defp gap_reason(_tenant_ref), do: :write_failed

  # The gap write is the last line of defence; if it fails, log loudly.
  defp lost(attrs, error, gap_error) do
    Logger.error("""
    [015 FR-021c] metering gap could not be recorded -- consumption is lost.
    unit: #{inspect(attrs)}
    write error: #{describe(error)}
    gap error: #{describe(gap_error)}
    """)

    :error
  end

  @doc """
  Builds the job for one consumption unit.
  """
  @spec new_unit(map()) :: Oban.Job.changeset()
  def new_unit(attrs) when is_map(attrs), do: new(%{"unit" => encode(attrs)})

  defp encode(attrs) do
    Map.new(attrs, fn {key, value} -> {Atom.to_string(key), encode_value(value)} end)
  end

  defp encode_value(%Decimal{} = value),
    do: %{"__type__" => "decimal", "value" => to_string(value)}

  defp encode_value(%DateTime{} = value),
    do: %{"__type__" => "datetime", "value" => DateTime.to_iso8601(value)}

  defp encode_value(value) when is_atom(value) and not is_boolean(value) and not is_nil(value),
    do: %{"__type__" => "atom", "value" => Atom.to_string(value)}

  defp encode_value(value), do: value

  defp decode(%{"unit" => unit}) when is_map(unit) do
    Map.new(unit, fn {key, value} -> {String.to_existing_atom(key), decode_value(value)} end)
  end

  defp decode(args), do: args

  # Used only on the rescue path, where `decode/1` itself may be what raised.
  defp decode_safely(args) do
    decode(args)
  rescue
    _error -> %{source: "unknown", source_event_id: nil}
  end

  defp decode_value(%{"__type__" => "decimal", "value" => value}), do: Decimal.new(value)

  defp decode_value(%{"__type__" => "datetime", "value" => value}) do
    {:ok, datetime, _offset} = DateTime.from_iso8601(value)
    datetime
  end

  # `to_existing_atom`: closed sets on the resource, so an unknown value is a
  # bug.
  defp decode_value(%{"__type__" => "atom", "value" => value}),
    do: String.to_existing_atom(value)

  defp decode_value(value), do: value

  defp describe(%{__exception__: true} = error), do: Exception.message(error)
  defp describe(error), do: inspect(error)
end
