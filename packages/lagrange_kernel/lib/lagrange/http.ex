defmodule Lagrange.Http do
  use Lagrange.Boundary, dirty_xrefs: [Lagrange.Integrations.ExchangeLog]

  @moduledoc """
  The one way the platform calls an outside service (`agents/FR-318`): the
  body is capped, the wait is capped, nothing is retried, and a failure names
  its kind.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Http.Redact

  @type kind :: :unreachable | :unauthorized | :too_large | :refused
  @type error :: %{kind: kind(), status: non_neg_integer() | nil, reason: term()}
  @typedoc "A 2xx answer."
  @type response :: Req.Response.t()

  @cap 2_000_000
  @defaults [
    retry: false,
    receive_timeout: 15_000,
    connect_options: [timeout: 5_000],
    compressed: false
  ]

  @typedoc """
  What a logged call names (`platform/FR-284`): the organization, the
  operation, optionally the connection and the message, the secret values
  the call carries and extra sensitive keys (`Lagrange.Http.Redact`).
  """
  @type log_context :: %{
          required(:tenant_id) => Ash.UUID.t(),
          required(:operation) => atom(),
          optional(:connection_id) => Ash.UUID.t() | nil,
          optional(:message_ref) => String.t() | nil,
          optional(:secrets) => [String.t()],
          optional(:keys) => [String.t()]
        }

  @doc """
  Every event a logged call emits: one exchange per call, and a failed
  write of its entry (`platform/FR-284`).
  """
  @spec events() :: [[atom()]]
  def events, do: [[:lagrange, :http, :exchange], [:lagrange, :http, :exchange_log_failed]]

  @doc """
  Performs `req_options` for `port`, reading at most `:cap` bytes of the body
  (default #{@cap}). A 2xx answer is `{:ok, response}`; anything else is an
  `t:error/0`.

  With `log: t:log_context/0` the call leaves one redacted exchange entry
  (`platform/FR-284`, `platform/FR-285`).
  """
  @spec request(atom(), keyword(), keyword()) :: {:ok, response()} | {:error, error()}
  def request(port, req_options, opts \\ []) do
    cap = Keyword.get(opts, :cap, @cap)

    options =
      @defaults
      |> Keyword.merge(req_options)
      |> Keyword.put(:into, &bounded(&1, &2, cap))

    case Keyword.fetch(opts, :log) do
      :error -> options |> Req.request() |> answer(port, cap)
      {:ok, log} -> logged(options, port, cap, log)
    end
  end

  defp logged(options, port, cap, log) do
    started = System.monotonic_time()
    {request, answer} = Req.run(options)

    duration_ms =
      System.convert_time_unit(System.monotonic_time() - started, :native, :millisecond)

    result =
      case answer do
        %Req.Response{} = response -> answer({:ok, response}, port, cap)
        exception -> answer({:error, exception}, port, cap)
      end

    outcome = outcome(result)

    Lagrange.Integrations.ExchangeLog.write(log, %{
      request: request,
      answer: answer,
      outcome: outcome,
      duration_ms: duration_ms
    })

    :telemetry.execute([:lagrange, :http, :exchange], %{duration_ms: duration_ms}, %{
      port: port,
      operation: log.operation,
      outcome: outcome
    })

    masked(result, port, log)
  end

  defp outcome({:ok, _response}), do: :ok
  defp outcome({:error, %{kind: kind}}), do: kind

  # `platform/FR-286`: the failure a logged call returns, and the line it
  # logs, carry no secret its log context names.
  defp masked({:ok, _response} = result, _port, _log), do: result

  defp masked({:error, error}, port, log) do
    error = %{
      error
      | reason:
          Redact.redact(error.reason,
            secrets: Map.get(log, :secrets, []),
            keys: Map.get(log, :keys, [])
          )
    }

    Logger.warning(
      "#{inspect(port)} #{log.operation} failed: #{describe(error)}: " <>
        inspect(error.reason, limit: 20, printable_limit: 512)
    )

    {:error, error}
  end

  @doc "A sentence naming the failure's kind, for what an agent or a person is told."
  @spec describe(error()) :: String.t()
  def describe(%{kind: :too_large}), do: "too large"
  def describe(%{kind: :unauthorized, status: status}), do: "unauthorized (#{status})"
  def describe(%{kind: :refused, status: status}), do: "refused (#{status})"

  def describe(%{kind: :unreachable, status: nil, reason: reason}),
    do: "unreachable (#{message(reason)})"

  def describe(%{kind: :unreachable, status: status}), do: "unreachable (#{status})"

  defp answer({:ok, %{body: :too_large} = response}, port, cap) do
    Logger.warning("#{inspect(port)} answered more than #{cap} bytes; the rest was not read")
    {:error, %{kind: :too_large, status: response.status, reason: {:cap, cap}}}
  end

  defp answer({:ok, %{status: status} = response}, _port, _cap) when status in 200..299,
    do: {:ok, response}

  defp answer({:ok, %{status: status, body: body}}, _port, _cap) when status in [401, 403],
    do: {:error, %{kind: :unauthorized, status: status, reason: body}}

  defp answer({:ok, %{status: status, body: body}}, _port, _cap) when status in 500..599,
    do: {:error, %{kind: :unreachable, status: status, reason: body}}

  defp answer({:ok, %{status: status, body: body}}, _port, _cap),
    do: {:error, %{kind: :refused, status: status, reason: body}}

  defp answer({:error, exception}, _port, _cap),
    do: {:error, %{kind: :unreachable, status: nil, reason: exception}}

  defp bounded({:data, _data}, {request, %{body: :too_large} = response}, _cap),
    do: {:halt, {request, response}}

  defp bounded({:data, data}, {request, response}, cap) do
    body = response.body <> data

    if byte_size(body) > cap,
      do: {:halt, {request, %{response | body: :too_large}}},
      else: {:cont, {request, %{response | body: body}}}
  end

  defp message(%{__exception__: true} = exception), do: Exception.message(exception)
  defp message(reason), do: inspect(reason)
end
