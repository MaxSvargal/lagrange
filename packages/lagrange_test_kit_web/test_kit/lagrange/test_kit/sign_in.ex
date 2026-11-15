if Mix.env() == :test do
  defmodule Lagrange.TestKit.SignIn do
    use Boundary, top_level?: true, check: [in: false, out: false]

    @moduledoc """
    Signs a member in for a LiveView test (`testing/FR-1183`): the conn's session holds
    what a completed sign-in leaves, so a mount on it runs as the member.

    That is the platform accounts' session: the member's token under the strategy's
    session key and the tenant the member belongs to.
    """
    @moduledoc tier: :public

    @compile {:no_warn_undefined,
              [Lagrange.Accounts.Binding, AshAuthentication.Jwt, AshAuthentication.Plug.Helpers]}

    @doc """
    `conn` with `member` signed in. Options: `tenant:`, the tenant to bind to when the
    member belongs to several; `sign_in:`, a `{Module, :function}` that signs the member in
    instead (default: `config :lagrange_test_kit_web, sign_in: {Module, :function}`), called
    once with the conn and the member. Raises, naming the member, when the member belongs to
    no tenant.
    """
    @spec sign_in(Plug.Conn.t(), struct(), keyword()) :: Plug.Conn.t()
    def sign_in(conn, member, opts \\ []) do
      case opts[:sign_in] || Application.get_env(:lagrange_test_kit_web, :sign_in) do
        {module, function} -> apply(module, function, [conn, member])
        nil -> platform_sign_in(conn, member, opts)
      end
    end

    defp platform_sign_in(conn, member, opts) do
      tenant_id = opts[:tenant] || tenant!(member)
      {:ok, token, _claims} = AshAuthentication.Jwt.token_for_user(member)

      conn
      |> Phoenix.ConnTest.init_test_session(%{"tenant_id" => tenant_id})
      |> AshAuthentication.Plug.Helpers.store_in_session(
        Ash.Resource.put_metadata(member, :token, token)
      )
    end

    @doc """
    Signs `member` in and mounts the LiveView at `path` through `Phoenix.LiveViewTest.live/2`,
    so the caller's module sets `@endpoint` and imports `Phoenix.ConnTest`, as for `live/2`.
    """
    defmacro live_as(conn, member, path, opts \\ []) do
      quote do
        require Phoenix.LiveViewTest

        Phoenix.LiveViewTest.live(
          Lagrange.TestKit.SignIn.sign_in(unquote(conn), unquote(member), unquote(opts)),
          unquote(path)
        )
      end
    end

    defp tenant!(member) do
      case Lagrange.Accounts.Binding.resolve_default(member) do
        {:ok, tenant_id} ->
          tenant_id

        {:error, :no_memberships} ->
          raise ArgumentError,
                "sign_in: #{name(member)} belongs to no tenant: no tenant was found"

        {:error, reason} ->
          raise ArgumentError,
                "sign_in: #{name(member)} has no single tenant (#{reason}); pass `tenant:`"
      end
    end

    defp name(member), do: to_string(Map.get(member, :email) || Map.get(member, :id))
  end
end
