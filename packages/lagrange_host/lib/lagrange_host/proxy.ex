defmodule LagrangeHost.Proxy do
  @moduledoc """
  The SOCKS5 proxy `host.converge` reaches the hosts through.

  `LAGRANGE_HOST_PROXY` holds the URL, `socks5://USER:PASSWORD@HOST:PORT`, or
  `LAGRANGE_HOST_PROXY_FILE` names a file holding it. The URL travels in the
  environment only, so it never reaches an argument list.

  Each proxy URL gets its own Ansible control path directory, so a direct
  ControlMaster still alive for the same host cannot carry the run past the proxy.
  """

  @url "LAGRANGE_HOST_PROXY"
  @file_var "LAGRANGE_HOST_PROXY_FILE"
  @connect "bin/socks5-connect.py"

  @doc "The environment that sends a playbook through the proxy `vars` name; empty when they name none."
  @spec env(%{optional(String.t()) => String.t()}) :: [{String.t(), String.t()}]
  def env(vars \\ System.get_env()) do
    case url(vars) do
      nil -> []
      url -> proxied(url, vars)
    end
  end

  @doc "The proxy's `host:port`, without its credential, or `nil`."
  @spec target(%{optional(String.t()) => String.t()}) :: String.t() | nil
  def target(vars \\ System.get_env()) do
    with url when is_binary(url) <- url(vars) do
      uri = URI.parse(url)
      "#{uri.host}:#{uri.port}"
    end
  end

  defp proxied(url, vars) do
    python =
      System.find_executable("python3") ||
        raise ArgumentError, "#{@url} needs python3 on the PATH for the ssh ProxyCommand"

    connect = Path.join(LagrangeHost.priv(), @connect)
    proxy_command = ~s(-o ProxyCommand="'#{python}' '#{connect}' %h %p")
    id = :sha256 |> :crypto.hash(url) |> Base.encode16(case: :lower) |> binary_part(0, 12)

    common_args =
      [vars["ANSIBLE_SSH_COMMON_ARGS"], proxy_command]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" ")

    [
      {@url, url},
      {"ANSIBLE_SSH_COMMON_ARGS", common_args},
      {"ANSIBLE_SSH_CONTROL_PATH_DIR", Path.join(System.user_home!(), ".ansible/cp-proxy-#{id}")}
    ]
  end

  defp url(vars) do
    case {vars[@url], vars[@file_var]} do
      {url, _file} when url not in [nil, ""] -> checked(url, @url)
      {_url, file} when file not in [nil, ""] -> file |> read() |> checked(file)
      _none -> nil
    end
  end

  defp read(file) do
    case File.read(file) do
      {:ok, body} -> String.trim(body)
      {:error, reason} -> raise ArgumentError, "#{file}: #{:file.format_error(reason)}"
    end
  end

  defp checked(url, source) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host, port: port}
      when scheme in ["socks5", "socks5h"] and host not in [nil, ""] and is_integer(port) ->
        url

      _other ->
        raise ArgumentError, "#{source} is not a socks5://[USER:PASSWORD@]HOST:PORT URL"
    end
  end
end
