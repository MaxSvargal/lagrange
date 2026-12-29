defmodule Lagrange.Integrations.ExchangeLog do
  @moduledoc """
  Writes the exchange entry for one logged outside call
  (`platform/FR-284`): the summaries redacted with the log context's
  secrets and keys (`platform/FR-285`), body excerpts capped at
  #{4096} bytes. The entry is written outside the caller's transaction.
  A failed write logs a warning naming the operation and never fails the call.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Http.Redact
  alias Lagrange.Integrations.ExchangeLogEntry

  @excerpt 4096
  @await_ms 2_000

  @typedoc """
  What `Lagrange.Http.request/3` knows about one call: the request as sent
  and the response or the exception that ended it. A call of another
  protocol (`Lagrange.Integrations.Context.record/4`) gives both as plain
  summary maps.
  """
  @type call :: %{
          request: struct() | map(),
          answer: Lagrange.Http.response() | Exception.t() | map(),
          outcome: :ok | Lagrange.Http.kind(),
          duration_ms: non_neg_integer()
        }

  @doc "The entry for `call` under `log`, written; `:ok` whatever the write's result."
  @spec write(map(), call()) :: :ok
  def write(log, call) do
    redact =
      &Redact.redact(&1, secrets: Map.get(log, :secrets, []), keys: Map.get(log, :keys, []))

    attributes = %{
      tenant_id: Map.fetch!(log, :tenant_id),
      connection_id: Map.get(log, :connection_id),
      message_ref: Map.get(log, :message_ref),
      operation: Map.fetch!(log, :operation),
      request: call.request |> request() |> redact.() |> cap(),
      response: call.answer |> response() |> redact.() |> cap(),
      duration_ms: call.duration_ms,
      outcome: call.outcome
    }

    if Ash.DataLayer.in_transaction?(ExchangeLogEntry),
      do: insert_apart(attributes),
      else: insert(attributes)
  end

  # An insert on the caller's connection would roll back with its transaction.
  defp insert_apart(attributes) do
    task =
      Task.Supervisor.async_nolink(Lagrange.Platform.Config.task_supervisor(), fn ->
        insert(attributes)
      end)

    case Task.yield(task, @await_ms) || Task.ignore(task) do
      {:ok, :ok} -> :ok
      {:exit, reason} -> failed(attributes.operation, inspect(reason))
      nil -> failed(attributes.operation, "no answer in #{@await_ms} ms")
    end
  end

  defp insert(attributes) do
    ExchangeLogEntry
    |> Ash.Changeset.for_create(:record, attributes, authorize?: false)
    |> Ash.create(tenant: attributes.tenant_id, authorize?: false)
    |> case do
      {:ok, _entry} ->
        :ok

      {:error, error} ->
        failed(attributes.operation, Exception.message(error))
    end
  end

  defp failed(operation, why) do
    Logger.warning("the exchange entry of #{inspect(operation)} was not written: " <> why)

    :telemetry.execute([:lagrange, :http, :exchange_log_failed], %{count: 1}, %{
      operation: operation
    })
  end

  defp request(%Req.Request{} = request) do
    %{
      "method" => request.method |> to_string() |> String.upcase(),
      "url" => URI.to_string(request.url),
      "headers" => request.headers,
      "body" => excerpt(request.body)
    }
  end

  defp request(%{} = summary) when not is_struct(summary), do: summary

  defp response(%Req.Response{} = response) do
    %{
      "status" => response.status,
      "headers" => response.headers,
      "body" => excerpt(response.body)
    }
  end

  defp response(%{__exception__: true} = exception),
    do: %{"error" => excerpt(Exception.message(exception))}

  defp response(%{} = summary) when not is_struct(summary), do: summary

  # Read with room past the cap, so a secret straddling it is still whole
  # when it is masked; cut to the cap after redaction.
  defp excerpt(nil), do: nil
  defp excerpt(:too_large), do: "(more than the call's cap)"

  defp excerpt(body) when is_binary(body) or is_list(body) do
    body
    |> IO.iodata_to_binary()
    |> binary_part_at_most(@excerpt * 2)
    |> String.replace_invalid()
  rescue
    ArgumentError -> "(not text)"
  end

  defp excerpt(body) when is_map(body), do: body |> Jason.encode!() |> excerpt()
  defp excerpt(_stream), do: "(streamed)"

  defp cap(%{"body" => body} = summary) when is_binary(body),
    do: %{summary | "body" => cut(body)}

  defp cap(%{"error" => error} = summary) when is_binary(error),
    do: %{summary | "error" => cut(error)}

  defp cap(summary), do: summary

  defp cut(text) when byte_size(text) > @excerpt,
    do: text |> binary_part(0, @excerpt) |> String.replace_invalid()

  defp cut(text), do: text

  defp binary_part_at_most(binary, size) when byte_size(binary) > size,
    do: binary_part(binary, 0, size)

  defp binary_part_at_most(binary, _size), do: binary
end
