defmodule LagrangeWeb.Plugs.RequireUser do
  @moduledoc """
  Refuses a request that carries no authenticated user.

  The controller counterpart of `LagrangeWeb.LiveUserAuth`'s
  `:live_user_required`: the same redirect target and the same
  `[:lagrange, :accounts, :access, :refused]` event, tagged with the module rather
  than the high-cardinality path. Needed because `/organizations` is a
  controller, since only a `Plug` can write the session.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"
  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%{assigns: %{current_user: user}} = conn, _opts) when not is_nil(user), do: conn

  def call(conn, _opts) do
    Lagrange.Accounts.Telemetry.access_refused(__MODULE__, :no_authenticated_user)

    conn
    |> remember_path()
    |> redirect(to: LagrangeWeb.Auth.Door.path(conn, "sign-in"))
    |> halt()
  end

  # Sign-in brings the person back to the page they asked for
  # (`accounts/FR-062`).
  defp remember_path(%{method: "GET"} = conn),
    do: put_session(conn, :return_to, Phoenix.Controller.current_path(conn))

  defp remember_path(conn), do: conn
end
