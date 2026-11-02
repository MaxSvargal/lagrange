defmodule LagrangeWeb.Plugs.Health do
  @moduledoc """
  `GET /health` (`platform/FR-094`): `200 ok` when the repo answers `SELECT 1`
  within two seconds, otherwise `503` naming the part that failed and no error
  detail. Mounted in the endpoint, ahead of the router and the request logger.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @timeout 2_000

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: method, request_path: "/health"} = conn, _opts)
      when method in ["GET", "HEAD"] do
    {status, body} = if healthy?(), do: {200, "ok"}, else: {503, "unavailable: repo"}

    conn
    |> put_resp_content_type("text/plain")
    |> put_resp_header("cache-control", "no-store")
    |> send_resp(status, body)
    |> halt()
  end

  def call(conn, _opts), do: conn

  defp healthy? do
    task = Task.async(&probe/0)

    case Task.yield(task, @timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, true} -> true
      _unhealthy -> false
    end
  end

  defp probe do
    match?({:ok, _result}, Lagrange.Resource.repo().query("SELECT 1", [], timeout: @timeout))
  rescue
    _error -> false
  catch
    _kind, _reason -> false
  end
end
