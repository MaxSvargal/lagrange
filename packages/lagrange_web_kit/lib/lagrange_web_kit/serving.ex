defmodule LagrangeWebKit.Serving do
  @moduledoc """
  `GET /_lagrange/serving`: 200 while the node serves, 503 once it drains
  (`deployment/FR-070`). Plugged first on every endpoint the edge balances,
  so the answer costs no session, parser or router. `/_axonn/serving` answers
  the same until 2026-12-31 (`deployment/FR-121`).
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{method: method, path_info: [root, "serving"]} = conn, _opts)
      when method in ["GET", "HEAD"] and root in ["_lagrange", "_axonn"] do
    {status, body} =
      if Lagrange.Platform.Serving.serving?(), do: {200, "serving"}, else: {503, "draining"}

    conn
    |> put_resp_content_type("text/plain")
    |> put_resp_header("cache-control", "no-store")
    |> send_resp(status, body)
    |> halt()
  end

  def call(conn, _opts), do: conn
end
