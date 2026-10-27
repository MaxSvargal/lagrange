defmodule LagrangeWeb.Plugs.TakePasskeyOffer do
  @moduledoc """
  Takes the `"offer_passkey"` flag a password sign-in leaves in the session
  (`studio/FR-359`) on the first page render after it, so the
  offer is shown once. `LagrangeWeb.Live.PasskeyOffer.session/1` hands it to
  that render's LiveView session.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Router
  import Plug.Conn

  def init(opts), do: opts

  def call(%{method: "GET"} = conn, _opts) do
    case get_session(conn, "offer_passkey") do
      true -> conn |> delete_session("offer_passkey") |> put_private(:passkey_offer, true)
      _none -> conn
    end
  end

  def call(conn, _opts), do: conn
end
