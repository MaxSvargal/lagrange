defmodule Lagrange.Integrations.Context do
  @moduledoc """
  What a provider adapter gets for one call (`platform/FR-292`): the
  connection's tenant, id, provider and settings, its revealed credentials
  as `secrets`, and `reference`, a stable client id for the message, the
  same on every attempt, `nil` for `check/1`. A provider that can SHOULD
  send `reference` to its service as the client message id.
  """
  @moduledoc tier: :public

  alias Lagrange.Integrations.Failure

  @derive {Inspect, except: [:secrets]}
  @enforce_keys [:tenant_id, :connection_id, :provider]
  defstruct [
    :tenant_id,
    :connection_id,
    :provider,
    :adapter,
    :reference,
    settings: %{},
    secrets: %{}
  ]

  @type t :: %__MODULE__{
          tenant_id: Ash.UUID.t(),
          connection_id: Ash.UUID.t(),
          provider: atom(),
          adapter: module() | nil,
          settings: map(),
          secrets: map(),
          reference: String.t() | nil
        }

  @doc """
  Makes one outside call for `context`'s connection through
  `Lagrange.Http.request/3`, as `operation`, logged with the connection,
  the message's reference and the credentials masked (`platform/FR-292`,
  `platform/FR-284`). The release's
  `config :lagrange_kernel, Lagrange.Integrations, req_options:` are merged
  under `req_options`.
  """
  @spec request(t(), atom(), keyword()) ::
          {:ok, Lagrange.Http.response()} | {:error, Lagrange.Http.error()}
  def request(%__MODULE__{} = context, operation, req_options) when is_atom(operation) do
    configured =
      :lagrange_kernel
      |> Lagrange.Config.get_env(Lagrange.Integrations, [])
      |> Keyword.get(:req_options, [])

    log = %{
      tenant_id: context.tenant_id,
      connection_id: context.connection_id,
      message_ref: context.reference,
      operation: operation,
      secrets: for({_field, value} <- context.secrets, is_binary(value), do: value),
      keys: sensitive_keys(context.adapter)
    }

    Lagrange.Http.request(
      context.provider,
      Keyword.merge(configured, req_options),
      log: log
    )
  end

  @doc """
  Runs `fun`, one outside exchange of a protocol other than HTTP, as
  `operation`, and writes its exchange entry (`platform/FR-310`): `summary`
  as the request and the summary `fun` gives back as the response, both
  masked with the credentials in their plain and base64 forms and the login
  encodings of SMTP AUTH (`\\0user\\0password`, `user:password`) for the
  `username` or `login` setting. `fun` returns `{result, response_summary}`;
  `record/4` returns `result`.
  """
  @spec record(t(), atom(), map(), (-> {result, map()})) :: result when result: term()
  def record(%__MODULE__{} = context, operation, summary, fun)
      when is_atom(operation) and is_map(summary) and is_function(fun, 0) do
    started = System.monotonic_time()
    {result, response} = fun.()
    duration = System.monotonic_time() - started

    log = %{
      tenant_id: context.tenant_id,
      connection_id: context.connection_id,
      message_ref: context.reference,
      operation: operation,
      secrets: secret_forms(context),
      keys: sensitive_keys(context.adapter)
    }

    Lagrange.Integrations.ExchangeLog.write(log, %{
      request: summary,
      answer: response,
      outcome: outcome(result),
      duration_ms: System.convert_time_unit(duration, :native, :millisecond)
    })

    result
  end

  @doc """
  A function that writes the exchange entry of one call a provider made
  through its own HTTP client, as `operation` (`platform/FR-362`): it takes
  `%{request:, answer:, outcome:, duration_ms:}`, the request and response as
  `Req` has them, and masks the credentials as `request/3` does.
  """
  @spec exchange(t(), atom()) :: (Lagrange.Integrations.ExchangeLog.call() -> :ok)
  def exchange(%__MODULE__{} = context, operation) when is_atom(operation) do
    log = %{
      tenant_id: context.tenant_id,
      connection_id: context.connection_id,
      message_ref: context.reference,
      operation: operation,
      secrets: for({_field, value} <- context.secrets, is_binary(value), do: value),
      keys: sensitive_keys(context.adapter)
    }

    &Lagrange.Integrations.ExchangeLog.write(log, &1)
  end

  defp secret_forms(%__MODULE__{secrets: secrets, settings: settings}) do
    user = settings[:username] || settings[:login]

    secrets
    |> Enum.filter(fn {_field, value} -> is_binary(value) end)
    |> Enum.flat_map(fn {_field, value} -> Lagrange.Mailer.Smtp.secrets(user, value) end)
    |> Enum.uniq()
  end

  defp outcome(:ok), do: :ok
  defp outcome({:ok, _answer}), do: :ok
  defp outcome({:error, %Failure{needs_person?: true}}), do: :unauthorized
  defp outcome({:error, %Failure{permanent?: true}}), do: :refused
  defp outcome(_transient), do: :unreachable

  defp sensitive_keys(nil), do: []

  defp sensitive_keys(adapter) do
    if Code.ensure_loaded?(adapter) and function_exported?(adapter, :sensitive_keys, 0),
      do: adapter.sensitive_keys(),
      else: []
  end
end
