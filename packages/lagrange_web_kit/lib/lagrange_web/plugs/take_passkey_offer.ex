defmodule LagrangeWeb.Plugs.TakePasskeyOffer do
  @moduledoc """
  Takes the `"offer_passkey"` flag a password sign-in (`true`) or a
  confirmation (`"native"`) leaves in the session on the first page render
  after it, so the offer is made once. `LagrangeWeb.Live.PasskeyOffer.session/1` hands it to
  that render's LiveView session.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"
  import Plug.Conn

  def init(opts), do: opts

  def call(%{method: "GET"} = conn, _opts) do
    case get_session(conn, "offer_passkey") do
      mode when mode in [true, "native"] ->
        conn |> delete_session("offer_passkey") |> put_private(:passkey_offer, mode)

      _none ->
        conn
    end
  end

  def call(conn, _opts), do: conn
end
