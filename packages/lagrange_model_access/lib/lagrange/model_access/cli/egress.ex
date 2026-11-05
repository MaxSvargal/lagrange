defmodule Lagrange.ModelAccess.Cli.Egress do
  @moduledoc """
  A CLI launch's one way out, as the launch sees it: the loopback port the
  platform's egress proxy publishes, and `confine/1`, which narrows a launch's
  network to it.

  The proxy itself lives with its caller, registered under `server/0`; a
  launch needs nothing from the module that serves it.
  """
  @moduledoc tier: :public

  @server __MODULE__

  # The CLI's own telemetry and update checks have nowhere to go through the
  # proxy that a launch needs, so they are not attempted.
  @quiet_traffic [{"CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC", "1"}]

  @doc "The name the platform's egress proxy registers under."
  @spec server() :: atom()
  def server, do: @server

  @doc """
  The loopback port the proxy listens on, or `nil` when it is not running.
  """
  @spec port(GenServer.server()) :: :inet.port_number() | nil
  def port(server \\ @server) do
    with pid when is_pid(pid) <- GenServer.whereis(server),
         {:ok, {_ip, port}} <- ThousandIsland.listener_info(pid) do
      port
    else
      _ -> nil
    end
  catch
    :exit, _ -> nil
  end

  @doc "The proxy URL a child is handed, or `nil` when it is not running."
  @spec url(GenServer.server()) :: String.t() | nil
  def url(server \\ @server) do
    case port(server) do
      nil -> nil
      port -> "http://127.0.0.1:#{port}"
    end
  end

  @doc """
  Narrows a CLI launch's network to the proxy: `egress:` confines the child
  to the proxy's port, and the environment tells it where that is.

  No proxy, no launch: when the proxy is not running, `egress:` becomes a
  value the confinement refuses, so the launch fails rather than running
  unconfined beside the platform credential.
  """
  @spec confine(keyword(), GenServer.server()) :: keyword()
  def confine(opts, server \\ @server) do
    case port(server) do
      nil ->
        Keyword.put(opts, :egress, :egress_proxy_not_running)

      port ->
        proxy = [
          {"HTTPS_PROXY", "http://127.0.0.1:#{port}"},
          {"HTTP_PROXY", "http://127.0.0.1:#{port}"}
          | @quiet_traffic
        ]

        opts
        |> Keyword.put(:egress, {:loopback_only, port})
        |> Keyword.update(:env, proxy, &pinned(&1, proxy))
    end
  end

  defp pinned(env, declared) do
    names = Enum.map(declared, &elem(&1, 0))

    Enum.reject(env, fn
      {name, _value} -> to_string(name) in names
      _other -> false
    end) ++ declared
  end
end
