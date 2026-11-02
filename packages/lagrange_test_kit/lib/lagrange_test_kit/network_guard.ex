defmodule LagrangeTestKit.NetworkGuard do
  @moduledoc """
  The default test run's Req adapter (`testing/FR-922`): a request to
  `localhost`, a `.localhost` or `.test` name, a loopback address or a host
  `install/1` names goes through `Req.Finch`; any other raises `RefusedHost`, naming
  the host. A `Req.Test` plug never reaches it. A suite without Req has nothing
  to guard.

  With `LAGRANGE_NETWORK_GUARD=record` a refusal is appended to
  `_build/test/network_guard.log` and the request goes through.
  """

  alias LagrangeTestKit.{Env, Tiers}

  @compile {:no_warn_undefined, [Req, Req.Finch]}

  defmodule RefusedHost do
    @moduledoc "A test reached a host outside its own run."
    defexception [:host, :url]

    @impl true
    def message(%{host: host, url: url}) do
      "#{host} is outside this test run (testing/FR-922): #{url}. Stub it with " <>
        "`plug: {Req.Test, ...}`, or run it in a declared `:network` or `:model` tier."
    end
  end

  @loopback ~w(localhost 127.0.0.1 ::1 0.0.0.0)
  @unguarded [:network, :model]

  @doc """
  Makes this module Req's default adapter, letting `hosts:` through as well. A
  run whose `excluded:` tiers leave a declared `:network` or `:model` in is
  unguarded.
  """
  @spec install(keyword()) :: :ok
  def install(opts \\ []) do
    if Code.ensure_loaded?(Req) and
         not unguarded?(Keyword.get(opts, :excluded, []), Tiers.tags()) do
      :persistent_term.put({__MODULE__, :hosts}, MapSet.new(Keyword.get(opts, :hosts, [])))
      Req.default_options(Keyword.put(Req.default_options(), :adapter, __MODULE__))
    end

    :ok
  end

  @doc false
  @spec unguarded?([atom()], [atom()]) :: boolean()
  def unguarded?(excluded, declared),
    do: Enum.any?(@unguarded, &(&1 in declared and &1 not in excluded))

  @doc false
  @spec allowed?(term()) :: boolean()
  def allowed?(host) when is_binary(host) do
    host = String.downcase(host)

    host in @loopback or String.starts_with?(host, "127.") or
      String.ends_with?(host, [".localhost", ".test"]) or
      MapSet.member?(:persistent_term.get({__MODULE__, :hosts}, MapSet.new()), host)
  end

  def allowed?(_host), do: true

  @doc false
  def run(%{url: url} = request) do
    cond do
      allowed?(url.host) ->
        Req.Finch.run(request)

      Env.get("LAGRANGE_NETWORK_GUARD") == "record" ->
        record(url)
        Req.Finch.run(request)

      true ->
        raise RefusedHost, host: url.host, url: URI.to_string(%{url | query: nil, userinfo: nil})
    end
  end

  defp record(url) do
    path = Path.join(Mix.Project.build_path(), "network_guard.log")
    File.mkdir_p!(Path.dirname(path))

    caller =
      Process.info(self(), :current_stacktrace)
      |> elem(1)
      |> Enum.find_value("?", fn {_m, _f, _a, location} ->
        file = to_string(location[:file])
        if String.ends_with?(file, "_test.exs"), do: "#{file}:#{location[:line]}"
      end)

    File.write!(path, "#{url.host}\t#{caller}\n", [:append])
  end
end
