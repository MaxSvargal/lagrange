if Mix.env() == :test do
  defmodule Lagrange.TestKit.SignIn do
    use Boundary, top_level?: true, check: [in: false, out: false]

    @moduledoc """
    Signs a member in for a LiveView test (`testing/FR-1183`): the conn's session holds
    what a completed sign-in leaves, so a mount on it runs as the member.

    That is the platform accounts' session: the member's token under the strategy's
    session key and the tenant the member belongs to. It is compiled only when the product
    depends on `lagrange_web_kit`; without it, a `live_as/4` that would sign in that way is a
    `CompileError` naming the package (`testing/FR-1088`).
    """
    @moduledoc tier: :public

    @compile {:no_warn_undefined,
              [Lagrange.Accounts.Binding, AshAuthentication.Jwt, AshAuthentication.Plug.Helpers]}

    @platform? Code.ensure_loaded?(Lagrange.Accounts.Binding)
    @missing "Lagrange.TestKit.SignIn signs in through the platform accounts' session, which " <>
               "needs lagrange_web_kit: add {:lagrange_web_kit, ...} to the product's deps, or " <>
               "name the product's own sign-in with " <>
               "`config :lagrange_test_kit_web, sign_in: {Module, :function}`"

    @doc """
    `conn` with `member` signed in. Options: `tenant:`, the tenant to bind to when the
    member belongs to several; `sign_in:`, a `{Module, :function}` that signs the member in
    instead (default: `config :lagrange_test_kit_web, sign_in: {Module, :function}`), called
    once with the conn and the member, or `:platform` for the platform accounts' session even
    when the config names another. Raises, naming the member, when the member belongs to no
    tenant.
    """
    @spec sign_in(Plug.Conn.t(), struct(), keyword()) :: Plug.Conn.t()
    def sign_in(conn, member, opts \\ []) do
      case sign_in_option(opts) do
        {module, function} -> apply(module, function, [conn, member])
        :platform -> platform_sign_in(conn, member, opts)
      end
    end

    @doc false
    @spec sign_in_as() :: {module(), atom()} | nil
    def sign_in_as, do: config(:sign_in_as) || if(config(:sign_in), do: {__MODULE__, :sign_in})

    @doc false
    @spec run_as({module(), atom()}, Plug.Conn.t(), term()) :: {Plug.Conn.t(), term()}
    def run_as({module, function}, conn, role) do
      case apply(module, function, [conn, role]) do
        {conn, tenant} -> {conn, tenant}
        conn -> {conn, (conn.private[:plug_session] || %{})["tenant_id"]}
      end
    end

    defp sign_in_option(opts), do: opts[:sign_in] || config(:sign_in) || :platform

    defp config(key), do: Lagrange.Config.get_env(:lagrange_test_kit_web, key)

    defp platform_sign_in(_conn, member, _opts) when not is_struct(member) do
      raise ArgumentError,
            "sign_in: #{inspect(member)} is no member; to sign a role in, name the product's " <>
              "own function with `config :lagrange_test_kit_web, sign_in_as: {Module, :function}`"
    end

    if @platform? do
      defp platform_sign_in(conn, member, opts) do
        tenant_id = opts[:tenant] || tenant!(member)
        {:ok, token, _claims} = AshAuthentication.Jwt.token_for_user(member)

        conn
        |> Phoenix.ConnTest.init_test_session(%{"tenant_id" => tenant_id})
        |> AshAuthentication.Plug.Helpers.store_in_session(
          Ash.Resource.put_metadata(member, :token, token)
        )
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
    else
      defp platform_sign_in(_conn, _member, _opts), do: raise(ArgumentError, @missing)
    end

    @doc """
    Signs `member` in and mounts the LiveView at `path` through `Phoenix.LiveViewTest.live/2`,
    so the caller's module sets `@endpoint` and imports `Phoenix.ConnTest`, as for `live/2`.
    """
    defmacro live_as(conn, member, path, opts \\ []) do
      if platform?(opts) and not Code.ensure_loaded?(Lagrange.Accounts.Binding),
        do:
          raise(CompileError, file: __CALLER__.file, line: __CALLER__.line, description: @missing)

      quote do
        require Phoenix.LiveViewTest

        Phoenix.LiveViewTest.live(
          Lagrange.TestKit.SignIn.sign_in(unquote(conn), unquote(member), unquote(opts)),
          unquote(path)
        )
      end
    end

    defp platform?(opts) when is_list(opts),
      do: sign_in_option(opts) == :platform

    defp platform?(_opts), do: false
  end
end
