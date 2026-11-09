defmodule LagrangeWeb.Plugs.ContentSecurityPolicy do
  @moduledoc """
  Sets the shell's `content-security-policy` when the response has none yet
  (`web-shell/FR-434`). It leads every pipeline
  `LagrangeWeb.Shell.Router.shell_pipelines/1` defines, and a product may put
  it in a pipeline of its own.

  The default loads scripts only from the endpoint's own and static origins
  and by the hash of each inline script the root layout renders. `csp:` is a
  `{module, function, args}` answering `[{directive, [source]}]` on each
  request: each source is added to the default's for that directive, and a
  directive the default lacks is added.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias LagrangeWeb.Shell.Live.ClientScope
  alias LagrangeWebKit.CSP

  @header "content-security-policy"

  @impl Plug
  def init(opts), do: Keyword.validate!(opts, csp: nil)

  @impl Plug
  def call(conn, opts) do
    case get_resp_header(conn, @header) do
      [] -> put_resp_header(conn, @header, policy(conn, opts[:csp]))
      _set -> conn
    end
  end

  defp policy(conn, extension) do
    endpoint = Phoenix.Controller.endpoint_module(conn)
    static = static_origin(endpoint)

    [
      {"default-src", ["'self'"]},
      {"script-src",
       ["'self'", static, LagrangeWeb.Layouts.theme_hash(), ClientScope.boot_hash()]},
      {"style-src", ["'self'", static, "'unsafe-inline'"]},
      {"img-src", ["'self'", static, "data:"]},
      {"font-src", ["'self'", static]},
      {"connect-src", ["'self'", CSP.socket_source(endpoint.url())]},
      {"frame-src", [if(endpoint.config(:code_reloader, false), do: "'self'")]},
      {"object-src", []},
      {"base-uri", ["'self'"]},
      {"frame-ancestors", ["'self'"]},
      {"form-action", ["'self'"]}
    ]
    |> extend(extra(extension))
    |> CSP.policy()
  end

  defp extra(nil), do: []
  defp extra({module, function, args}), do: apply(module, function, args)

  defp extend(directives, extra) do
    Enum.reduce(extra, directives, fn {directive, sources}, acc ->
      case List.keyfind(acc, directive, 0) do
        {^directive, kept} -> List.keyreplace(acc, directive, 0, {directive, kept ++ sources})
        nil -> acc ++ [{directive, sources}]
      end
    end)
  end

  defp static_origin(endpoint) do
    static = origin(endpoint.static_url())
    if static != origin(endpoint.url()), do: static
  end

  defp origin(url) do
    %URI{scheme: scheme, host: host, port: port} = URI.parse(url)

    if port == URI.default_port(scheme),
      do: "#{scheme}://#{host}",
      else: "#{scheme}://#{host}:#{port}"
  end
end
