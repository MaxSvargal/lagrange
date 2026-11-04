defmodule Lagrange.Hosting.StripeConnect do
  @moduledoc """
  Stripe calls made for a person's own account (`sandbox/FR-244`,
  `sandbox/FR-245`): Connect OAuth, the account a key belongs to, and its
  webhook endpoints. Not the platform's billing (`Lagrange.Billing.Conversion`).

  Configured under `config :lagrange_hosting, Lagrange.Hosting.StripeConnect`: `client_id`
  (the platform's Connect client id), `secret_key` (the platform's key, for
  the OAuth calls) and `req_options`, the seam a test stubs.
  """
  @moduledoc tier: :public

  @authorize_url "https://connect.stripe.com/oauth/authorize"
  @connect_base "https://connect.stripe.com"
  @api_base "https://api.stripe.com"

  alias Lagrange.Billing.Providers.Stripe.Request

  @type error :: Request.error()

  @doc "Whether the platform can offer the Stripe sign-in."
  @spec configured?() :: boolean()
  def configured?, do: is_binary(client_id()) and client_id() != ""

  @doc "Stripe's sign-in page for the platform's Connect client, returning to `redirect_uri`."
  @spec authorize_url(String.t(), String.t()) :: {:ok, String.t()} | {:error, :not_configured}
  def authorize_url(state, redirect_uri) do
    if configured?() do
      query =
        URI.encode_query(
          response_type: "code",
          client_id: client_id(),
          scope: "read_write",
          state: state,
          redirect_uri: redirect_uri
        )

      {:ok, @authorize_url <> "?" <> query}
    else
      {:error, :not_configured}
    end
  end

  @doc "Exchanges a sign-in's code for the connected account's key."
  @spec exchange(String.t()) ::
          {:ok, %{access_token: String.t(), livemode: boolean(), stripe_user_id: String.t()}}
          | {:error, error()}
  def exchange(code) do
    form = [grant_type: "authorization_code", code: code]

    with {:ok, body} <- request(:post, @connect_base, "/oauth/token", platform_key(), form: form) do
      {:ok,
       %{
         access_token: body["access_token"],
         livemode: body["livemode"] == true,
         stripe_user_id: body["stripe_user_id"]
       }}
    end
  end

  @doc "Revokes the platform's access to a connected account."
  @spec deauthorize(String.t()) :: :ok | {:error, error()}
  def deauthorize(account_id) do
    form = [client_id: client_id(), stripe_user_id: account_id]

    with {:ok, _body} <-
           request(:post, @connect_base, "/oauth/deauthorize", platform_key(), form: form),
         do: :ok
  end

  @doc "The account `key` belongs to: its id and display name."
  @spec account(String.t()) ::
          {:ok, %{id: String.t(), name: String.t() | nil}} | {:error, error()}
  def account(key) do
    with {:ok, body} <- request(:get, @api_base, "/v1/account", key, []) do
      {:ok, %{id: body["id"], name: account_name(body)}}
    end
  end

  @doc "The account's webhook endpoints."
  @spec endpoints(String.t()) :: {:ok, [map()]} | {:error, error()}
  def endpoints(key) do
    with {:ok, body} <-
           request(:get, @api_base, "/v1/webhook_endpoints", key, params: [limit: 100]) do
      {:ok, body["data"] || []}
    end
  end

  @doc "Creates an endpoint at `url` for `events`, tagged with the project it serves."
  @spec create_endpoint(String.t(), String.t(), [String.t()], String.t()) ::
          {:ok, %{id: String.t(), secret: String.t()}} | {:error, error()}
  def create_endpoint(key, url, events, project_ref) do
    form =
      [{"url", url}, {"metadata[lagrange_project]", project_ref}] ++
        (events |> Enum.with_index() |> Enum.map(fn {e, i} -> {"enabled_events[#{i}]", e} end))

    with {:ok, body} <- request(:post, @api_base, "/v1/webhook_endpoints", key, form: form) do
      {:ok, %{id: body["id"], secret: body["secret"]}}
    end
  end

  @doc "Deletes an endpoint; one already gone is `:ok`."
  @spec delete_endpoint(String.t(), String.t()) :: :ok | {:error, error()}
  def delete_endpoint(key, id) do
    case request(:delete, @api_base, "/v1/webhook_endpoints/" <> id, key, []) do
      {:ok, _body} -> :ok
      {:error, {:stripe, 404, _message}} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "A sentence for a failed call, never carrying a key."
  @spec describe(term()) :: String.t()
  def describe({:stripe, status, message}), do: "Stripe answered #{status}: #{message}"

  def describe(%{__exception__: true} = error),
    do: "Stripe could not be reached: #{Exception.message(error)}"

  def describe(:not_configured), do: "Stripe sign-in is not configured on this platform"
  def describe(other), do: "Stripe call failed: #{inspect(other)}"

  defp request(method, base, path, key, options) do
    Request.request(
      method,
      path,
      key,
      [base_url: base, req_options: config(:req_options, [])] ++ options
    )
  end

  defp account_name(body) do
    get_in(body, ["settings", "dashboard", "display_name"]) ||
      get_in(body, ["business_profile", "name"]) || body["email"]
  end

  defp client_id, do: config(:client_id, nil)
  defp platform_key, do: config(:secret_key, nil)

  defp config(key, default) do
    :lagrange_hosting |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(key, default)
  end
end
