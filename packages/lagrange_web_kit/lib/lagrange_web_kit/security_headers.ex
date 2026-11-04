defmodule LagrangeWebKit.SecurityHeaders do
  @moduledoc """
  The headers every response of an endpoint carries, error pages included
  when plugged ahead of the router. `nosniff` always; `:csp` is an
  `{module, function, args}` answering the policy per request; `:headers`
  are further `{name, value}` pairs.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: Keyword.validate!(opts, csp: nil, headers: [])

  @impl true
  def call(conn, opts) do
    conn
    |> put_csp(opts[:csp])
    |> merge_resp_headers(opts[:headers])
    |> put_resp_header("x-content-type-options", "nosniff")
  end

  defp put_csp(conn, nil), do: conn

  defp put_csp(conn, {module, function, args}),
    do: put_resp_header(conn, "content-security-policy", apply(module, function, args))
end
