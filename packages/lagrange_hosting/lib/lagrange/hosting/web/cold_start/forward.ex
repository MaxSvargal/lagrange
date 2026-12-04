defmodule Lagrange.Hosting.Web.ColdStart.Forward do
  @moduledoc """
  Sends a request `Lagrange.Hosting.Web.ColdStart` held to its woken sandbox,
  with its method, headers and body, and answers with the application's own
  response (`sandbox/FR-348`).
  """
  @moduledoc tier: :internal

  import Plug.Conn

  require Logger

  alias Lagrange.Hosting.GatewayBackend
  alias Lagrange.Hosting.Routing.RouteSource

  @max_bytes 8_000_000
  @hop_headers ~w(connection keep-alive proxy-connection te trailer transfer-encoding upgrade content-length)

  @doc "Whether `conn` is a browser page load, which is redirected rather than forwarded."
  @spec page?(Plug.Conn.t()) :: boolean()
  def page?(conn), do: conn |> get_req_header("accept") |> Enum.any?(&(&1 =~ ~r/text\/html/i))

  @doc "Reads `conn`'s body once, up to 8 MB."
  @spec read(Plug.Conn.t()) ::
          {:ok, binary(), Plug.Conn.t()} | {:too_large, Plug.Conn.t()} | {:error, term()}
  def read(conn) do
    case read_body(conn, length: @max_bytes) do
      {:ok, body, conn} -> {:ok, body, conn}
      {:more, _partial, conn} -> {:too_large, conn}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  One try before `deadline`: the conn answered by the application, `:not_yet`
  while the sandbox does not run or its application does not listen, or
  `:failed` once the request may have reached it.
  """
  @spec attempt(Plug.Conn.t(), binary(), String.t(), integer()) ::
          {:ok, Plug.Conn.t()} | :not_yet | :failed
  def attempt(conn, body, environment_id, deadline) do
    case GatewayBackend.sandbox_report(environment_id) do
      {:ok, %{state: :running, address: address}} ->
        send_upstream(conn, body, RouteSource.upstream(address), deadline)

      _not_running ->
        :not_yet
    end
  end

  @doc "The request's path and query string."
  @spec target(Plug.Conn.t()) :: String.t()
  def target(%Plug.Conn{query_string: ""} = conn), do: conn.request_path
  def target(conn), do: conn.request_path <> "?" <> conn.query_string

  # Only a refused connection is tried again: nothing reached the application.
  defp send_upstream(conn, body, address, deadline) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 1)

    case Req.request(
           method: conn.method,
           url: "http://#{address}#{target(conn)}",
           headers: Enum.reject(conn.req_headers, fn {name, _} -> name in @hop_headers end),
           body: body,
           receive_timeout: remaining,
           connect_options: [timeout: remaining],
           retry: false,
           redirect: false,
           decode_body: false,
           compressed: false
         ) do
      {:ok, %Req.Response{} = response} ->
        {:ok, answer_from(conn, response)}

      {:error, %Req.TransportError{reason: :econnrefused}} ->
        :not_yet

      {:error, reason} ->
        Logger.warning("cold start: forwarding a held request failed: #{inspect(reason)}")
        :failed
    end
  end

  defp answer_from(conn, %Req.Response{status: status, headers: headers, body: body}) do
    headers
    |> Enum.reject(fn {name, _} -> name in @hop_headers end)
    |> Enum.reduce(%{conn | resp_headers: []}, fn {name, values}, conn ->
      Enum.reduce(values, conn, &prepend_resp_headers(&2, [{name, &1}]))
    end)
    |> send_resp(status, body)
    |> halt()
  end
end
