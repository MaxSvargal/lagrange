defmodule Lagrange.Hosting.AiToken do
  @moduledoc """
  The per-project `LAGRANGE_AI_TOKEN` an application reaches the AI gateway
  with, bound to the project's `chat` install: removing the item revokes it
  (`metering/FR-028`).
  """
  @moduledoc tier: :public
  require Logger

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Installation

  @item "chat"
  @prefix "axai_"
  @salt "ai gateway tokens"

  @doc "The token of `project_ref`'s `chat` install."
  @spec issue(String.t()) :: {:ok, String.t()} | {:error, :not_installed}
  def issue(project_ref) do
    case Hosting.list_installations(project_ref,
           query: [filter: [item: @item], limit: 1],
           authorize?: false
         ) do
      {:ok, [installation]} -> {:ok, @prefix <> installation.id <> "." <> mac(installation)}
      _none -> {:error, :not_installed}
    end
  end

  @doc "The project and tenant a token was issued for, while its install stands."
  @spec resolve(term()) ::
          {:ok, %{project_ref: String.t(), tenant_ref: String.t()}} | {:error, :unknown_token}
  def resolve(@prefix <> rest) do
    with [id, given] <- String.split(rest, ".", parts: 2),
         {:ok, _uuid} <- Ecto.UUID.cast(id),
         {:ok, %Installation{item: @item} = installation} <-
           Ash.get(Installation, id, authorize?: false, not_found_error?: false),
         true <- Plug.Crypto.secure_compare(given, mac(installation)) do
      {:ok, %{project_ref: installation.project_ref, tenant_ref: installation.owner_ref}}
    else
      _unknown -> {:error, :unknown_token}
    end
  end

  def resolve(_token), do: {:error, :unknown_token}

  @doc """
  What the application's environment file carries for the gateway: the
  token and the gateway's address, or nothing without a `chat` install.
  """
  @spec deliverables(String.t()) :: [%{name: String.t(), secret: String.t()}]
  def deliverables(project_ref) do
    case {issue(project_ref), gateway_url()} do
      {{:ok, token}, nil} ->
        Logger.error(
          "the AI gateway's `:gateway_url` is not set: project #{project_ref}'s chat answers not_configured"
        )

        tokens(token)

      {{:ok, token}, url} ->
        tokens(token) ++
          [
            %{name: "LAGRANGE_AI_GATEWAY", secret: url},
            %{name: "AXONN_AI_GATEWAY", secret: url}
          ]

      {{:error, :not_installed}, _url} ->
        []
    end
  end

  # An application generated before the rename reads the old names.
  defp tokens(token) do
    [
      %{name: "LAGRANGE_AI_TOKEN", secret: token},
      %{name: "AXONN_AI_TOKEN", secret: token}
    ]
  end

  @doc "The gateway's base address as an application reaches it, `nil` when unset."
  @spec gateway_url() :: String.t() | nil
  def gateway_url, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:gateway_url]

  defp mac(installation) do
    :hmac
    |> :crypto.mac(:sha256, key(), installation.id <> ":" <> installation.project_ref)
    |> Base.url_encode64(padding: false)
  end

  # PBKDF2 per request is the cost of every gateway call; the key is derived
  # once per secret.
  defp key do
    secret = Lagrange.Config.fetch_env!(:lagrange_kernel, :token_signing_secret)

    case :persistent_term.get({__MODULE__, :key}, nil) do
      {^secret, key} ->
        key

      _underived ->
        key = Plug.Crypto.KeyGenerator.generate(secret, @salt)
        :persistent_term.put({__MODULE__, :key}, {secret, key})
        key
    end
  end
end
