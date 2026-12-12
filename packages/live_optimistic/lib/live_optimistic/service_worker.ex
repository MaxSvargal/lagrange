defmodule LiveOptimistic.ServiceWorker do
  @moduledoc """
  Serves `live_optimistic`'s service worker at `/live_optimistic_sw.js` and
  passes every other request on (`web-shell/FR-1958`). Plug it in the
  endpoint, before the router:

      plug LiveOptimistic.ServiceWorker
  """
  @behaviour Plug

  import Plug.Conn

  @source Path.expand("../../assets/js/sw.js", __DIR__)
  @external_resource @source
  @body File.read!(@source)

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{method: "GET", path_info: ["live_optimistic_sw.js"]} = conn, _opts) do
    conn
    |> put_resp_content_type("text/javascript")
    |> put_resp_header("service-worker-allowed", "/")
    |> put_resp_header("cache-control", "no-cache")
    |> send_resp(200, @body)
    |> halt()
  end

  def call(conn, _opts), do: conn
end
