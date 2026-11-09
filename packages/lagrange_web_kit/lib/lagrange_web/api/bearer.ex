defmodule LagrangeWeb.Api.Bearer do
  @moduledoc """
  Authenticates `Authorization: Bearer <secret>` and builds the scope the
  token's member would have in Studio, narrowed by the token's grants in
  `scope.context.api_grants` (`api/FR-002`). A missing, revoked or expired
  token, or one whose member has left the organization, is a 401 before any
  action runs. `public:` lists the `{method, path_info}` pairs served
  without a token, such as the OpenAPI document.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias LagrangeWeb.Api.Errors

  @impl Plug
  def init(opts), do: Keyword.get(opts, :public, [])

  @impl Plug
  def call(conn, public) do
    if {conn.method, conn.path_info} in public, do: conn, else: authenticate(conn)
  end

  defp authenticate(conn) do
    with {:ok, secret} <- secret(conn),
         {:ok, token} <- Accounts.authenticate_api_token(secret),
         {:ok, scope} <- Binding.bind(token.user, token.tenant_id) do
      scope = %{scope | context: Map.put(scope.context, :api_grants, token.scopes)}
      {:ok, context} = Ash.Scope.ToOpts.get_context(scope)

      conn
      |> assign(:scope, scope)
      |> assign(:api_token, token)
      |> Ash.PlugHelpers.set_actor(scope.actor)
      |> Ash.PlugHelpers.set_tenant(scope.tenant)
      |> Ash.PlugHelpers.set_context(context)
    else
      {:error, reason}
      when reason in [:tenant_suspended, :tenant_offboarding, :tenant_provisioning] ->
        Errors.send_errors(conn, 403, [
          Errors.error(403, code: to_string(reason), detail: "The organization is not active.")
        ])

      _refused ->
        conn
        |> put_resp_header(
          "www-authenticate",
          ~s(Bearer realm="#{Lagrange.Config.product_slug()}")
        )
        |> Errors.send_errors(401, [
          Errors.error(401,
            code: "invalid_token",
            detail: "Send a live API token as `Authorization: Bearer <token>`."
          )
        ])
    end
  end

  defp secret(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> secret | _] when secret != "" -> {:ok, String.trim(secret)}
      _absent -> :error
    end
  end
end
