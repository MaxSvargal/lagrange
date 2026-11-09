defmodule LagrangeWebKit.CSP do
  @moduledoc """
  Builds a `content-security-policy` value from `{directive, sources}` pairs.
  """

  @doc """
  Joins each directive with its sources. A `nil` or empty source is dropped,
  and a directive left with none is `'none'`.
  """
  @spec policy([{String.t(), [String.t() | nil]}]) :: String.t()
  def policy(directives) do
    Enum.map_join(directives, "; ", fn {directive, sources} ->
      case Enum.reject(sources, &(&1 in [nil, ""])) do
        [] -> "#{directive} 'none'"
        kept -> "#{directive} #{Enum.join(kept, " ")}"
      end
    end)
  end

  @doc """
  The `ws:` or `wss:` origin of an endpoint's `url`, for `connect-src`:
  `'self'` covers a socket only in CSP 3.
  """
  @spec socket_source(String.t()) :: String.t()
  def socket_source(url) do
    %URI{host: host, port: port, scheme: scheme} = URI.parse(url)
    ws = if scheme == "https", do: "wss", else: "ws"

    if port == URI.default_port(scheme), do: "#{ws}://#{host}", else: "#{ws}://#{host}:#{port}"
  end

  @doc """
  The `script-src` source that lets an inline script with exactly this text
  run: `'sha256-<base64>'`.
  """
  @spec hash(String.t()) :: String.t()
  def hash(script), do: "'sha256-#{Base.encode64(:crypto.hash(:sha256, script))}'"
end
