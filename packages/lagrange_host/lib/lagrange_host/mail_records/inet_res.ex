defmodule LagrangeHost.MailRecords.InetRes do
  @moduledoc "`LagrangeHost.MailRecords.Resolver` over `:inet_res` (`deployment/FR-365`)."
  @behaviour LagrangeHost.MailRecords.Resolver

  @impl true
  def lookup(:txt, name) do
    for record <- :inet_res.lookup(String.to_charlist(name), :in, :txt),
        do: record |> Enum.map(&List.to_string/1) |> Enum.join()
  end

  def lookup(type, name) when type in [:a, :aaaa] do
    for address <- :inet_res.lookup(String.to_charlist(name), :in, type),
        do: address |> :inet.ntoa() |> List.to_string()
  end

  def lookup(:ptr, address) do
    with {:ok, ip} <- :inet.parse_address(String.to_charlist(address)),
         {:ok, {:hostent, name, aliases, _type, _length, _list}} <- :inet_res.gethostbyaddr(ip) do
      Enum.map([name | aliases], &List.to_string/1)
    else
      _ -> []
    end
  end
end
