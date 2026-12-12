defmodule LagrangeWeb.TenantSession do
  @moduledoc """
  The one place a session is told which organization it is bound to.

  ## Why a module for one `put_session/3`

  Binding is the only thing in this application that makes a request's answer
  depend on an organization: `LagrangeWeb.Plugs.BindOrganization` refuses a
  session whose binding no longer holds, the product's `Plugs.FrontDoor` chooses a
  destination from it, and `LagrangeWeb.Live.ScopeHook` rebuilds the scope from
  it. Every one of those reads **this** key, so a second writer spelling it a
  second way does not fail -- it writes a session nothing reads, and the person
  is bounced back out of the workspace with no error anywhere to say why.

  Two writers bind: `LagrangeWeb.SessionBinding.enter/3`, which a product's
  organization picker and invitation page call, and the front door, which
  creates an organization for a visitor's brief.

  ⚠️ Writes only: each reader matches the value its own way, so only the key's
  spelling and the single write are shared.
  """
  @moduledoc tier: :public

  # ⚠️ A string, not an atom: the readers look up `"tenant_id"`, and a value
  # written under `:tenant_id` is invisible to them.
  @key "tenant_id"

  @token "user_token"

  @doc """
  Binds this session to `tenant_id`.

  Says nothing about whether the binding is *allowed* -- that is
  `Lagrange.Accounts.Binding.bind/2`'s, and every caller here has already been
  through it. This writes the answer down.
  """
  @spec bind(Plug.Conn.t(), Ash.UUID.t()) :: Plug.Conn.t()
  def bind(conn, tenant_id) when is_binary(tenant_id) do
    # The session is recorded where it is bound, and its row in the
    # organization it leaves is dropped (`accounts/FR-066`).
    Lagrange.Accounts.BoundSessions.bound(
      conn.assigns[:current_user],
      tenant_id,
      Plug.Conn.get_session(conn, @token),
      Plug.Conn.get_session(conn, @key),
      client(conn)
    )

    Plug.Conn.put_session(conn, @key, tenant_id)
  end

  defp client(conn) do
    address = LagrangeWeb.Auth.Throttle.source(conn).client

    %{
      client_address: if(address != "unknown", do: address),
      user_agent: conn |> Plug.Conn.get_req_header("user-agent") |> List.first()
    }
  end

  # Unbinds this session for `reason`, as when the product's authority stops
  # admitting its organization (`accounts/FR-060`), or on sign-out (`accounts/FR-072`).
  @doc false
  @spec unbind(Plug.Conn.t(), Lagrange.Accounts.Telemetry.ended_reason()) :: Plug.Conn.t()
  def unbind(conn, reason) do
    Lagrange.Accounts.BoundSessions.left(
      conn.assigns[:current_user],
      Plug.Conn.get_session(conn, @key),
      Plug.Conn.get_session(conn, @token),
      reason
    )

    Plug.Conn.delete_session(conn, @key)
  end
end
