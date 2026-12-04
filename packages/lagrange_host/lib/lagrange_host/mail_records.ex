defmodule LagrangeHost.MailRecords do
  @moduledoc """
  The DNS records each mail domain of a host needs, and whether DNS holds them
  (`deployment/FR-365`). Reads the public DKIM key over ssh, never the private one, and
  changes nothing on the host or in DNS.
  """

  alias LagrangeHost.Inventory

  @type resolver :: module() | %{optional({atom(), String.t()}) => [String.t()]}
  @type runner :: (String.t(), [String.t()], keyword() -> {String.t(), non_neg_integer()})

  @doc """
  The lines to print and the failures for the host `opts[:host]` names. `opts[:resolver]`
  is a `LagrangeHost.MailRecords.Resolver` or a map of `{type, name}` to answers;
  `opts[:runner]` runs ssh.
  """
  @spec check(LagrangeHost.config(), Path.t(), keyword()) ::
          {:ok, [String.t()], [String.t()]} | {:error, String.t()}
  def check(config, root, opts \\ []) do
    resolver = Keyword.get(opts, :resolver, LagrangeHost.MailRecords.InetRes)
    runner = Keyword.get(opts, :runner, &System.cmd/3)

    inventory = Inventory.load(config, root)

    with {:ok, host} <- Inventory.resolve(inventory, config, opts[:host]),
         {:ok, rows} <- rows(inventory),
         {:ok, addresses} <- addresses(inventory, host, resolver) do
      hostname = Inventory.get(inventory, "lagrange_mail_hostname") || host.name
      selector = Inventory.get(inventory, "lagrange_mail_dkim_selector") || "lagrange"

      results =
        Enum.map(rows, &domain(&1, addresses, selector, host.ssh, runner, resolver)) ++
          [reverse(addresses, hostname, resolver)]

      {:ok, Enum.flat_map(results, &elem(&1, 0)), Enum.flat_map(results, &elem(&1, 1))}
    end
  end

  defp rows(inventory) do
    products = Inventory.get(inventory, "lagrange_products") || []
    declared = for %{"mail_domain" => domain} <- products, is_binary(domain), do: domain
    single = Inventory.get(inventory, "lagrange_mail_domain")

    cond do
      Inventory.get(inventory, "lagrange_mail") not in [true, "true", "yes"] ->
        {:error, "the inventory does not set lagrange_mail, so the host sends no mail"}

      declared != [] ->
        {:ok, declared}

      is_binary(single) and single != "" ->
        {:ok, [single]}

      true ->
        {:error, "the inventory names no mail_domain and no lagrange_mail_domain"}
    end
  end

  defp addresses(inventory, host, resolver) do
    target = host.ssh |> String.split("@") |> List.last()
    extra = List.wrap(Inventory.get(inventory, "lagrange_host_addresses"))

    found =
      Enum.flat_map([target | extra], fn name ->
        if ip?(name),
          do: [name],
          else: lookup(resolver, :a, name) ++ lookup(resolver, :aaaa, name)
      end)

    case Enum.uniq(found) do
      [] -> {:error, "no address for #{target}; set lagrange_host_addresses"}
      list -> {:ok, list}
    end
  end

  defp domain(domain, addresses, selector, ssh, runner, resolver) do
    {spf_lines, spf_fail} = spf(domain, addresses, resolver)
    {dkim_lines, dkim_fail} = dkim(domain, selector, ssh, runner, resolver)
    {dmarc_lines, dmarc_fail} = dmarc(domain, resolver)
    {spf_lines ++ dkim_lines ++ dmarc_lines, spf_fail ++ dkim_fail ++ dmarc_fail}
  end

  defp spf(domain, addresses, resolver) do
    mechanisms = Enum.map(addresses, &(if(ip6?(&1), do: "ip6:", else: "ip4:") <> &1))
    line = "SPF   #{domain}  TXT, add to its v=spf1 record: #{Enum.join(mechanisms, " ")}"
    records = resolver |> lookup(:txt, domain) |> Enum.filter(&String.starts_with?(&1, "v=spf1"))
    tokens = records |> Enum.flat_map(&String.split/1) |> MapSet.new()

    failures =
      case Enum.reject(mechanisms, &MapSet.member?(tokens, &1)) do
        [] -> []
        _missing when records == [] -> ["SPF #{domain}: DNS has no v=spf1 record"]
        missing -> ["SPF #{domain}: the v=spf1 record lacks #{Enum.join(missing, " ")}"]
      end

    {[line], failures}
  end

  defp dkim(domain, selector, ssh, runner, resolver) do
    name = "#{selector}._domainkey.#{domain}"
    path = "/etc/opendkim/keys/#{domain}/#{selector}.txt"

    case runner.("ssh", [ssh, "cat", path], stderr_to_stdout: true) do
      {out, 0} ->
        case key(out) do
          nil ->
            {[], ["DKIM #{name}: #{path} on the host holds no p= value"]}

          held ->
            line = ~s(DKIM  #{name}  TXT "v=DKIM1; k=rsa; p=#{held}")
            published = resolver |> lookup(:txt, name) |> Enum.join() |> key()

            failures =
              cond do
                published == held -> []
                published == nil -> ["DKIM #{name}: DNS has no key"]
                true -> ["DKIM #{name}: DNS holds another key than the host's"]
              end

            {[line], failures}
        end

      {_out, status} ->
        {[], ["DKIM #{name}: ssh #{ssh} could not read #{path} (exit #{status})"]}
    end
  end

  defp key(text) do
    compact = String.replace(text, ~r/[\s"()]/, "")

    case Regex.run(~r/(?:^|;)p=([A-Za-z0-9+\/=]+)/, compact) do
      [_all, key] -> key
      nil -> nil
    end
  end

  defp dmarc(domain, resolver) do
    name = "_dmarc.#{domain}"

    if resolver |> lookup(:txt, name) |> Enum.any?(&String.starts_with?(&1, "v=DMARC1")),
      do: {[], []},
      else:
        {[~s(DMARC #{name}  TXT "v=DMARC1; p=none")],
         ["DMARC #{name}: DNS has no v=DMARC1 record"]}
  end

  defp reverse(addresses, hostname, resolver) do
    wanted = normalize(hostname)

    forward =
      Enum.map(lookup(resolver, :a, wanted) ++ lookup(resolver, :aaaa, wanted), &normalize/1)

    Enum.reduce(addresses, {[], []}, fn address, {lines, failures} ->
      line = "PTR   #{address}  should name #{wanted}, and #{wanted} #{address}"
      names = resolver |> lookup(:ptr, address) |> Enum.map(&normalize/1)

      failure =
        cond do
          wanted not in names ->
            ["PTR #{address}: reverse DNS does not name #{wanted}"]

          normalize(address) not in forward ->
            ["PTR #{address}: #{wanted} does not resolve back to it"]

          true ->
            []
        end

      {lines ++ [line], failures ++ failure}
    end)
  end

  defp lookup(resolver, type, name) when is_map(resolver), do: Map.get(resolver, {type, name}, [])
  defp lookup(resolver, type, name), do: resolver.lookup(type, name)

  defp normalize(name), do: name |> String.trim_trailing(".") |> String.downcase()

  defp ip?(name), do: match?({:ok, _}, :inet.parse_address(String.to_charlist(name)))
  defp ip6?(address), do: String.contains?(address, ":")
end
