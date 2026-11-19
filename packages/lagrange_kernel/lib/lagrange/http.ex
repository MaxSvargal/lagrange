defmodule Lagrange.Http do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  The one way the platform calls an outside service (`agents/FR-318`): the
  body is capped, the wait is capped, nothing is retried, and a failure names
  its kind.
  """
  @moduledoc tier: :public

  require Logger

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

  @doc """
  Performs `req_options` for `port`, reading at most `:cap` bytes of the body
  (default #{@cap}). A 2xx answer is `{:ok, response}`; anything else is an
  `t:error/0`.
  """
  @spec request(atom(), keyword(), keyword()) :: {:ok, Req.Response.t()} | {:error, error()}
  def request(port, req_options, opts \\ []) do
    cap = Keyword.get(opts, :cap, @cap)

    @defaults
    |> Keyword.merge(req_options)
    |> Keyword.put(:into, &bounded(&1, &2, cap))
    |> Req.request()
    |> answer(port, cap)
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
