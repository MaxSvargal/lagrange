defmodule Lagrange.Hosting.PaymentWebhook do
  @moduledoc """
  Keeps one Stripe webhook endpoint at a project's production address and its
  signing secret in `STRIPE_WEBHOOK_SECRET` (`sandbox/FR-245`), and connects a
  pasted key to the account it belongs to (`sandbox/FR-244`). Runs on the
  platform's side, unauthorized; `Lagrange.Hosting.Workers.RegisterPaymentWebhook`
  is its caller.
  """
  @moduledoc tier: :public
  require Logger

  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting
  alias Lagrange.Hosting.StripeConnect

  @key LagrangePayments.secret_key_name()
  @webhook_secret LagrangePayments.webhook_secret_name()

  @doc "The name of the secret holding the account's key."
  @spec key_name() :: String.t()
  def key_name, do: @key

  @doc "The name of the secret holding the endpoint's signing secret."
  @spec webhook_secret_name() :: String.t()
  def webhook_secret_name, do: @webhook_secret

  @doc """
  Brings the project's connection and endpoint in line with its key, its
  declaration and its production address. `{:error, reason}` is recorded on
  the connection as `webhook_error`.
  """
  @spec register(String.t()) :: :ok | {:error, term()}
  def register(project_ref) do
    case {secret_key(project_ref), connection(project_ref)} do
      {nil, nil} ->
        :ok

      {nil, connection} ->
        Hosting.disconnect_payment(connection, authorize?: false)

      {key, connection} ->
        with {:ok, account} <- StripeConnect.account(key),
             {:ok, connection} <- connected(project_ref, connection, account, key) do
          endpoint(project_ref, connection, key)
        end
        |> recorded(project_ref)
    end
  end

  @doc "Deletes every endpoint on the account that this project registered."
  @spec remove_endpoints(String.t(), map(), String.t()) :: :ok | {:error, term()}
  def remove_endpoints(project_ref, connection, key) do
    with {:ok, endpoints} <- StripeConnect.endpoints(key) do
      endpoints
      |> Enum.filter(&ours?(&1, project_ref, connection, nil))
      |> delete_all(key)
    end
  end

  @doc "The project's own Stripe key, or nil while it has none."
  @spec key(String.t()) :: String.t() | nil
  def key(project_ref) do
    case Hosting.application_secrets_for_install(project_ref,
           authorize?: false,
           query: [filter: [name: @key]]
         ) do
      {:ok, [%{secret: secret}]} when is_binary(secret) and secret != "" -> secret
      _none -> nil
    end
  end

  defp secret_key(project_ref) do
    with key when is_binary(key) <- key(project_ref),
         mode when mode != :not_a_secret_key <- PaymentProviders.Key.mode(key) do
      key
    else
      _none -> nil
    end
  end

  @doc """
  Clears a secret's value. A secret the application declares is declared
  again, so it stays listed and its platform default applies.
  """
  @spec unset_secret(String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def unset_secret(project_ref, name, opts) do
    with {:ok, rows} <-
           Hosting.list_application_secrets(
             project_ref,
             Keyword.put(opts, :query, filter: [name: name])
           ) do
      Enum.reduce_while(rows, :ok, fn row, :ok ->
        case unset(row, project_ref, name, opts) do
          :ok -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    end
  end

  defp unset(row, project_ref, name, opts) do
    with :ok <- Hosting.remove_application_secret(row, opts) do
      if row.declared_by_build do
        params = %{needed_for: row.needed_for, default: row.default}

        with {:ok, _} <- Hosting.declare_application_secret(project_ref, name, params, opts),
             do: :ok
      else
        :ok
      end
    end
  end

  @doc """
  Where the project's production environment answers: its newest active
  custom domain, else its derived address. Nil before one exists.
  """
  @spec address(String.t()) :: String.t() | nil
  def address(project_ref) do
    with {:ok, [environment | _]} <-
           Hosting.list_environments(
             authorize?: false,
             query: [filter: [project_id: project_ref, purpose: :production], limit: 1]
           ),
         hostname when is_binary(hostname) <- hostname(environment.id) do
      "https://" <> hostname
    else
      _none -> nil
    end
  end

  defp hostname(environment_id) do
    case Routing.list_domains(environment_id,
           authorize?: false,
           query: [
             filter: [kind: :custom, status: :active],
             sort: [verified_at: :desc_nils_last, attached_at: :desc],
             limit: 1
           ]
         ) do
      {:ok, [%{hostname: hostname}]} ->
        hostname

      _none ->
        case Routing.Address.for_environment(environment_id) do
          {:ok, hostname} -> hostname
          {:error, _none} -> nil
        end
    end
  end

  defp connection(project_ref) do
    case Hosting.payment_connection(project_ref, authorize?: false) do
      {:ok, connection} -> connection
      {:error, _unreadable} -> nil
    end
  end

  defp connected(
         project_ref,
         %{account_id: id, livemode: live} = connection,
         %{id: id} = account,
         key
       ) do
    if live == (PaymentProviders.Key.mode(key) == :live),
      do: {:ok, connection},
      else: connect(project_ref, account, key)
  end

  defp connected(project_ref, _other, account, key), do: connect(project_ref, account, key)

  defp connect(project_ref, account, key) do
    Hosting.connect_payment(
      project_ref,
      %{
        account_id: account.id,
        account_name: account.name,
        livemode: PaymentProviders.Key.mode(key) == :live,
        connected_by: :pasted_key
      },
      authorize?: false
    )
  end

  defp endpoint(project_ref, connection, key) do
    case {declared?(project_ref), address(project_ref)} do
      {true, address} when is_binary(address) ->
        move(project_ref, connection, key, address <> LagrangePayments.webhook_path())

      _not_needed_or_unpublished ->
        :ok
    end
  end

  defp move(
         _project_ref,
         %{webhook_url: url, webhook_endpoint_id: id, webhook_error: nil},
         _key,
         url
       )
       when is_binary(id),
       do: :ok

  defp move(project_ref, connection, key, url) do
    with {:ok, endpoints} <- StripeConnect.endpoints(key),
         :ok <-
           endpoints |> Enum.filter(&ours?(&1, project_ref, connection, url)) |> delete_all(key),
         {:ok, created} <-
           StripeConnect.create_endpoint(
             key,
             url,
             PaymentProviders.Providers.Stripe.events(),
             project_ref
           ),
         {:ok, _secret} <-
           Hosting.put_application_secret(
             project_ref,
             @webhook_secret,
             created.secret,
             %{set_by: "platform"},
             authorize?: false
           ),
         {:ok, _connection} <-
           Hosting.record_payment_webhook(
             connection,
             %{webhook_endpoint_id: created.id, webhook_url: url, webhook_error: nil},
             authorize?: false
           ) do
      :ok
    end
  end

  defp ours?(endpoint, project_ref, connection, url) do
    project_ref in [
      get_in(endpoint, ["metadata", "lagrange_project"]),
      get_in(endpoint, ["metadata", "axonn_project"])
    ] or
      (is_binary(connection.webhook_endpoint_id) and
         endpoint["id"] == connection.webhook_endpoint_id) or
      (is_binary(url) and endpoint["url"] == url)
  end

  defp delete_all(endpoints, key) do
    Enum.reduce_while(endpoints, :ok, fn endpoint, :ok ->
      case StripeConnect.delete_endpoint(key, endpoint["id"]) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp declared?(project_ref) do
    match?(
      {:ok, [_ | _]},
      Hosting.list_application_secrets(project_ref,
        authorize?: false,
        query: [filter: [name: @webhook_secret]]
      )
    )
  end

  defp recorded(:ok, _project_ref), do: :ok

  defp recorded({:error, reason}, project_ref) do
    message = StripeConnect.describe(reason)
    Logger.warning("payment webhook of project #{project_ref} not registered: #{message}")

    with %{} = connection <- connection(project_ref) do
      Hosting.record_payment_webhook(connection, %{webhook_error: message}, authorize?: false)
    end

    {:error, reason}
  end
end
