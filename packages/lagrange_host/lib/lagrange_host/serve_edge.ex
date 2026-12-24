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
  @static_keys ~w(name domains root port prefix home encode header_remove adopt)
  @encodings ~w(gzip zstd)
  # A static row names a site file, not an account: `NAME.caddy`, so a hand-made file named after
  # its domain can be adopted (`scr/001` of serve-the-edge-without-owning-the-host).
  @stem ~r/\A(?=.{1,128}\z)[a-z0-9][a-z0-9-]*(\.[a-z0-9-]+)*\z/
  @header_name ~r/\A[A-Za-z0-9][A-Za-z0-9-]*\z/
  @root ~r{\A/[A-Za-z0-9_./+@-]*\z}
  @static_var "lagrange_serve_static_sites"
  @gate_var "lagrange_serve_gate"

  @doc """
  `:ok` for an unset or empty `lagrange_serve_gate` with no proxied static row, or a gate whose `row`
  is a serving row's serve name and whose `check` is a local `port` and `path` (`deployment/FR-401`).
  """
  @spec check_gate(term(), term(), [map()]) :: :ok | {:error, String.t()}
  def check_gate(gate, static, serving) when gate in [nil, %{}] do
    case Enum.find(List.wrap(static), &match?(%{"port" => _}, &1)) do
      nil -> check_static(static, serving)
      row -> refuse(row["name"], "port", "needs #{@gate_var}")
    end
  end

  def check_gate(%{"row" => row} = gate, static, serving) do
    check = Map.get(gate, "check")
    names = for %{"name" => name, "serve" => serve} <- serving, do: serve["name"] || name

    cond do
      Map.keys(gate) -- ~w(row check) != [] ->
        {:error, "#{@gate_var} holds row and check only"}

      row not in names ->
        {:error, "#{@gate_var}: row is the serve name of a serving row"}

      not check?(check) ->
        {:error, "#{@gate_var}: check holds the port and the path of the sign-in check"}

      true ->
        check_static(static, serving)
    end
  end

  def check_gate(_gate, _static, _serving),
    do: {:error, "#{@gate_var} is a mapping of row and check"}

  defp check?(%{"port" => port, "path" => "/" <> _} = check),
    do: is_integer(port) and port > 0 and map_size(check) == 2

  defp check?(_check), do: false

  @doc """
  `:ok` for an unset, empty or valid `lagrange_serve_static_sites`, else the first refusal, which
  names the row and the key (`deployment/FR-401`). `serving` is the loop rows, whose `serve`
  names and domains a static row may not reuse.
  """
  @spec check_static(term(), [map()]) :: :ok | {:error, String.t()}
  def check_static(rows, serving \\ [])
  def check_static(nil, _serving), do: :ok

  def check_static(rows, serving) when is_list(rows) do
    with :ok <- Enum.find_value(rows, :ok, &row_error/1), do: collisions(rows, serving)
  end

  def check_static(_other, _serving),
    do: {:error, "#{@static_var} is a list of mappings, one per static site"}

  defp row_error(%{} = row) do
    name = Map.get(row, "name")
    label = if is_binary(name), do: name, else: "(no name)"

    with :ok <- unknown(row, label),
         :ok <- field(row, label, "name", is_binary(name) and Regex.match?(@stem, name)),
         :ok <- field(row, label, "domains", domains?(row["domains"])),
         :ok <- target(row, label),
         :ok <- optional(row, label, "prefix", &root?/1),
         :ok <- optional(row, label, "home", &root?/1),
         :ok <- optional(row, label, "encode", &encode?/1),
         :ok <- optional(row, label, "header_remove", &headers?/1),
         :ok <- optional(row, label, "adopt", &is_boolean/1) do
      nil
    end
  end

  defp row_error(_other), do: {:error, "#{@static_var}: a row is a mapping"}

  # A row serves a directory or is proxied to a port, never both.
  defp target(%{"port" => _, "root" => _}, label), do: refuse(label, "port", "excludes root")

  defp target(%{"port" => port}, label),
    do: field(nil, label, "port", is_integer(port) and port in 1..65_535)

  defp target(row, label), do: field(row, label, "root", root?(row["root"]))

  defp unknown(row, label) do
    case Enum.find(Map.keys(row), &(&1 not in @static_keys)) do
      nil -> :ok
      key -> refuse(label, key, "is not one of #{Enum.join(@static_keys, ", ")}")
    end
  end

  defp field(_row, _label, _key, true), do: :ok
  defp field(_row, label, key, false), do: refuse(label, key, hint(key))

  defp optional(row, label, key, valid) do
    case Map.fetch(row, key) do
      :error -> :ok
      {:ok, value} -> if valid.(value), do: :ok, else: refuse(label, key, hint(key))
    end
  end

  defp refuse(label, key, text), do: {:error, "#{@static_var}: row #{label}: #{key} #{text}"}

  defp hint("name"), do: "is a site file name (a-z, 0-9, - and . between them)"
  defp hint("domains"), do: "is a non-empty list of host names"
  defp hint("root"), do: "is an absolute directory without spaces"
  defp hint("port"), do: "is a port from 1 to 65535"
  defp hint("prefix"), do: "is an absolute path without spaces"
  defp hint("home"), do: "is an absolute path without spaces"
  defp hint("encode"), do: "is a list of #{Enum.join(@encodings, ", ")}"
  defp hint("header_remove"), do: "is a list of header names"
  defp hint("adopt"), do: "is true or false"

  defp domains?([_ | _] = list), do: Enum.all?(list, &(is_binary(&1) and Regex.match?(@host, &1)))
  defp domains?(_other), do: false

  defp root?(root), do: is_binary(root) and Regex.match?(@root, root)
  defp encode?(list), do: is_list(list) and Enum.all?(list, &(&1 in @encodings))

  defp headers?(list),
    do: is_list(list) and Enum.all?(list, &(is_binary(&1) and Regex.match?(@header_name, &1)))

  defp collisions(rows, serving) do
    names = Enum.map(serving, & &1["name"])
    served = for %{"serve" => %{"domain" => domain}} <- serving, do: String.downcase(domain)
    claim(rows, MapSet.new(names), MapSet.new(served))
  end

  defp claim([], _names, _domains), do: :ok

  defp claim([row | rest], names, domains) do
    name = row["name"]
    mine = Enum.map(row["domains"], &String.downcase/1)

    cond do
      name in names ->
        refuse(name, "name", "is already used by a serving row or another static site")

      taken = Enum.find(mine, &(&1 in domains)) ->
        refuse(
          name,
          "domains",
          "holds #{taken}, which a serving row or another static site serves"
        )

      true ->
        claim(rest, MapSet.put(names, name), MapSet.union(domains, MapSet.new(mine)))
    end
  end
end
