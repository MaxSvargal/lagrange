defmodule Lagrange.Hosting.Web.TlsAuthorize do
  @moduledoc """
  The edge's on-demand TLS ask, loopback only (`web-shell/FR-432`): `200`
  when `?domain=` is a hostname the platform serves, `403` otherwise.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = fetch_query_params(conn)

    status =
      case Lagrange.Hosting.Routing.authorize_hostname(conn.query_params["domain"]) do
        :authorized -> 200
        _refused -> 403
      end

    conn |> send_resp(status, "") |> halt()
  end
end
