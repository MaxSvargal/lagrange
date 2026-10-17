defmodule Axonn.ModelAccess.Cli.TenantKey do
  @moduledoc """
  The key an organization supplied for the provider the platform runs on, put
  on a launch of that organization's work (`model-access/FR-039`) and retired
  when the provider refuses it (`model-access/FR-040`).

  The secret is read here and goes to the child's environment only: it is not
  put on the attribution, logged or returned past `Cli.Invoke`.
  """

  alias Axonn.Engine.Roles.Model.Harness.Wire
  alias Axonn.ModelAccess
  alias Axonn.ModelAccess.Cli.Env
  alias Axonn.ModelAccess.Cli.Interruption

  require Logger

  @provider "anthropic"
  @key_name "ANTHROPIC_API_KEY"
  @other_providers ~w(CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX)

  @type held :: %{id: String.t(), tenant_ref: String.t(), secret: String.t()}

  @doc "The provider a registered key funds runs on."
  @spec provider() :: String.t()
  def provider, do: @provider

  @doc """
  The tenant's active key for a launch with `opts`, or `:none`.

  `:none` for a launch that names its own credential or runs on another
  provider, for an attribution with no tenant, and whenever the lookup
  fails: a run is never refused for want of a key.
  """
  @spec hold(keyword(), map()) :: {:ok, held()} | :none
  def hold(opts, attribution) do
    env = Keyword.get(opts, :env, [])

    with tenant when is_binary(tenant) and tenant != "" <- tenant_ref(attribution),
         false <- Env.credential_supplied?(env),
         false <- other_provider?(env) do
      lookup(tenant)
    else
      _ -> :none
    end
  end

  @doc "Whether `tenant_ref` holds an active key for the provider runs use."
  @spec funded?(String.t()) :: boolean()
  def funded?(tenant_ref) when is_binary(tenant_ref), do: match?({:ok, _key}, lookup(tenant_ref))

  @doc """
  `opts` for the attempt on the tenant's key: the key in `:env`, no platform
  credential beside it, and `:on_event` holding back the harness's own
  authentication failure.
  """
  @spec keyed(keyword(), held()) :: keyword()
  def keyed(opts, %{secret: secret}) do
    opts =
      opts
      |> Keyword.update(:env, [{@key_name, secret}], &(&1 ++ [{@key_name, secret}]))
      |> Keyword.put(:platform_credentials, false)

    case Keyword.fetch(opts, :on_event) do
      {:ok, on_event} -> Keyword.put(opts, :on_event, guard(on_event))
      :error -> opts
    end
  end

  @doc """
  `opts` for the relaunch on the platform's credential after a refused key.

  The refused launch claimed its `:session_id`, which the harness refuses a
  second time as in use, so a preset id is replaced by a fresh one.
  """
  @spec relaunch(keyword()) :: keyword()
  def relaunch(opts) do
    case Keyword.has_key?(opts, :session_id) do
      true -> Keyword.put(opts, :session_id, Ash.UUID.generate())
      false -> opts
    end
  end

  @doc "Whether a driver's answer is the provider refusing the key it was given."
  @spec refused?(term()) :: boolean()
  def refused?({:error, %Interruption{reason: {:not_authenticated, _detail}}}), do: true
  def refused?({:error, {:not_authenticated, _detail}}), do: true
  def refused?(_answer), do: false

  @doc """
  Retires the credential `key` came from, unless it has changed since: a key
  rotated while the old one was being refused stays active.
  """
  @spec retire(held()) :: :ok
  def retire(%{id: id, tenant_ref: tenant_ref, secret: secret}) do
    with {:ok, %{status: :active, secret: current} = credential} <-
           ModelAccess.get_credential(id, authorize?: false),
         true <- to_string(current) == secret,
         {:ok, _expired} <- ModelAccess.expire_credential(credential, authorize?: false) do
      Logger.warning(
        "model access: the provider refused tenant #{tenant_ref}'s key; " <>
          "it is expired and the run goes on the platform's credential"
      )
    end

    :ok
  rescue
    _error -> :ok
  end

  defp tenant_ref(%{tenant_ref: tenant_ref}), do: tenant_ref
  defp tenant_ref(_attribution), do: nil

  defp other_provider?(env) do
    Enum.any?(env, fn
      {name, _value} -> to_string(name) in @other_providers
      _other -> false
    end)
  end

  defp lookup(tenant_ref) do
    case ModelAccess.funding_credentials(tenant_ref, @provider,
           authorize?: false,
           query: [limit: 1]
         ) do
      {:ok, [%{id: id, secret: secret}]} when not is_nil(secret) ->
        {:ok, %{id: id, tenant_ref: tenant_ref, secret: to_string(secret)}}

      _none_or_failed ->
        :none
    end
  rescue
    _error -> :none
  end

  # The harness answers a refused key with a synthetic reply flagged
  # `authentication_failed` and an error result. Neither is the run's
  # account, since the run goes on again.
  defp guard(nil), do: nil

  defp guard(on_event) when is_function(on_event, 1) do
    refused = :atomics.new(1, [])

    fn event ->
      cond do
        :atomics.get(refused, 1) == 1 ->
          :ok

        authentication_failed?(event) ->
          :atomics.put(refused, 1, 1)
          :ok

        true ->
          on_event.(event)
      end
    end
  end

  defp guard(other), do: other

  defp authentication_failed?(event) when is_map(event),
    do: match?(%{"error" => "authentication_failed"}, Wire.raw(event))

  defp authentication_failed?(_event), do: false
end
