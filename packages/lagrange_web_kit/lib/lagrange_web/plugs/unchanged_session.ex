defmodule LagrangeWeb.Plugs.UnchangedSession do
  @moduledoc """
  Sends no session cookie when a request leaves the session as it found it.
  A cookie session is written back whole, so a request that only touched it
  would put back the session it was sent with, over whatever a request
  beside it held there meanwhile, such as a brief held before sign-in.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    found = get_session(conn)

    register_before_send(conn, fn conn ->
      if conn.private[:plug_session_info] == :write and get_session(conn) == found,
        do: put_private(conn, :plug_session_info, :ignore),
        else: conn
    end)
  end
end
