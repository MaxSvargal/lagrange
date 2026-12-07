defmodule PaymentProviders.Http do
  @moduledoc """
  The one way a payment provider is called: the body is
  capped, the wait is capped, nothing is retried, and a failure names its
  kind through `kind/1`.

  A 2xx answer with a JSON object is `{:ok, body}`. Any other answer is
  `{:error, {provider, status, body}}`, its body `:too_large` when it was
  longer than the cap; a request that never got an answer is
  `{:error, exception}`.

  When the options carry `on_exchange:`, a one-argument function, each
  call is handed to it as
  `%{request:, answer:, outcome:, duration_ms:}`, so a caller logs the
  exchange its own way.
  """
  @moduledoc tier: :internal

  require Logger

  @type kind :: :unreachable | :unauthorized | :too_large | :refused
  @type error :: {atom(), non_neg_integer(), term()} | Exception.t()

  @cap 2_000_000
  @defaults [
    retry: false,
    receive_timeout: 15_000,
    connect_options: [timeout: 5_000],
    compressed: false
  ]

  @doc """
  Performs `call` (`:method`, `:url`, `:form`, `:json`, `:headers`) on top
  of `base`, the provider's options, for `provider`, reading at most `:cap`
  bytes of the body (default #{@cap}) and handing the exchange to
  `:on_exchange`.
  """
  @spec request(atom(), keyword(), keyword(), keyword()) :: {:ok, map()} | {:error, error()}
  def request(provider, base, call, opts \\ []) do
    cap = Keyword.get(opts, :cap, @cap)

    request =
      @defaults
      |> Keyword.merge(base)
      |> Req.new()
      |> Req.merge(call)
      |> Req.merge(into: &bounded(&1, &2, cap))

    started = System.monotonic_time()
    {request, outcome} = Req.run(request)
    duration = System.monotonic_time() - started

    result =
      case outcome do
        %Req.Response{} = response -> answer({:ok, response}, provider, cap)
        exception -> answer({:error, exception}, provider, cap)
      end

    exchanged(request, outcome, result, duration, opts[:on_exchange])
    result
  end

  defp exchanged(request, answer, result, duration, on_exchange) do
    case on_exchange do
      fun when is_function(fun, 1) ->
        fun.(%{
          request: request,
          answer: answer,
          outcome: if(match?({:ok, _body}, result), do: :ok, else: kind(elem(result, 1))),
          duration_ms: System.convert_time_unit(duration, :native, :millisecond)
        })

      _unset ->
        :ok
    end
  end

  @doc "The kind of a failure `request/4` returned."
  @spec kind(error()) :: kind()
  def kind({_provider, _status, :too_large}), do: :too_large
  def kind({_provider, status, _body}) when status in [401, 403], do: :unauthorized
  def kind({_provider, status, _body}) when status in 500..599, do: :unreachable
  def kind({_provider, status, _body}) when is_integer(status), do: :refused
  def kind(_exception), do: :unreachable

  defp answer({:ok, %{body: :too_large} = response}, provider, cap) do
    Logger.warning("#{provider} answered more than #{cap} bytes; the rest was not read")
    {:error, {provider, response.status, :too_large}}
  end

  defp answer({:ok, %Req.Response{status: status, body: %{} = body}}, _provider, _cap)
       when status in 200..299,
       do: {:ok, body}

  defp answer({:ok, response}, provider, _cap),
    do: {:error, {provider, response.status, response.body}}

  defp answer({:error, reason}, _provider, _cap), do: {:error, reason}

  defp bounded({:data, _data}, {request, %{body: :too_large} = response}, _cap),
    do: {:halt, {request, response}}

  defp bounded({:data, data}, {request, response}, cap) do
    body = response.body <> data

    if byte_size(body) > cap,
      do: {:halt, {request, %{response | body: :too_large}}},
      else: {:cont, {request, %{response | body: body}}}
  end
end
