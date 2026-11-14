defmodule LagrangeHost.ServeEdge do
  @moduledoc """
  The variables that let a loop host share its Caddy edge with other things
  (`deployment/FR-398`, `deployment/FR-401`).

  `lagrange_serve_caddy_global` is a map of typed Caddyfile global options:
  `https_port` and `http_port` (integers 1 to 65535, different from each other),
  `auto_https` (`off`, `disable_redirects`, `disable_certs` or `ignore_loaded_certs`),
  `default_sni` (a host name) and `protocols` (a non-empty list of `h1`, `h2`, `h3`).
  Any other key is refused, because a free-form passthrough would let the next incident
  be a typo.

  Every refusal names the key, and none names a value that could be a secret.
  """

  @keys ~w(https_port http_port auto_https default_sni protocols)
  @auto_https ~w(off disable_redirects disable_certs ignore_loaded_certs)
  @protocols ~w(h1 h2 h3)
  @host ~r/\A(?=.{1,253}\z)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*\z/i
  @var "lagrange_serve_caddy_global"

  @doc "`:ok` for an unset, empty or valid `lagrange_serve_caddy_global`, else the first refusal."
  @spec check_global(term()) :: :ok | {:error, String.t()}
  def check_global(nil), do: :ok

  def check_global(%{} = global) do
    with :ok <- known(global), :ok <- values(global), do: ports(global)
  end

  def check_global(_other), do: {:error, "#{@var} is one mapping of Caddyfile global options"}

  defp known(global) do
    case Enum.find(Map.keys(global), &(&1 not in @keys)) do
      nil -> :ok
      key -> {:error, "#{@var}: key #{inspect(key)} is not one of #{Enum.join(@keys, ", ")}"}
    end
  end

  defp values(global) do
    Enum.find_value(@keys, :ok, fn key ->
      with {:ok, value} <- Map.fetch(global, key), false <- valid?(key, value) do
        {:error, "#{@var}: #{key} #{expect(key)}"}
      else
        _ -> nil
      end
    end)
  end

  defp valid?(key, port) when key in ~w(https_port http_port),
    do: is_integer(port) and port in 1..65_535

  defp valid?("auto_https", value), do: value in @auto_https
  defp valid?("default_sni", value), do: is_binary(value) and Regex.match?(@host, value)

  defp valid?("protocols", [_ | _] = list), do: Enum.all?(list, &(&1 in @protocols))
  defp valid?("protocols", _other), do: false

  defp expect(key) when key in ~w(https_port http_port), do: "is an integer from 1 to 65535"
  defp expect("auto_https"), do: "is one of #{Enum.join(@auto_https, ", ")}"
  defp expect("default_sni"), do: "is a host name"
  defp expect("protocols"), do: "is a non-empty list of #{Enum.join(@protocols, ", ")}"

  defp ports(%{"https_port" => same, "http_port" => same}),
    do: {:error, "#{@var}: http_port is the same as https_port"}

  defp ports(_global), do: :ok
end
