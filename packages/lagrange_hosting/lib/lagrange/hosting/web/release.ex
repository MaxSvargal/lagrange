defmodule Lagrange.Hosting.Web.Release do
  @moduledoc "The commit the running release was built from, as plain text, loopback only (`web-shell/FR-432`)."
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, Lagrange.Platform.Release.commit() <> "\n")
    |> halt()
  end
end
