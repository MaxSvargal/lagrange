defmodule Gatehouse.OpenSpec.HostAddresses do
  @moduledoc """
  Fails on a `host:` value of the committed `.gatehouse.exs` that is an
  address, an `@`, an IP address or a `:port`, rather than a host name of
  the person's hosts file (`coding-loop/FR-703`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @value ~r/\bhost:\s*"([^"]*)"/

  @impl true
  def findings(root) do
    case System.cmd("git", ["show", ":.gatehouse.exs"], cd: root, stderr_to_stdout: true) do
      {text, 0} -> scan(text)
      _ -> []
    end
  end

  defp scan(text) do
    for {line, n} <- Enum.with_index(String.split(text, "\n"), 1),
        [_, value] <- Regex.scan(@value, line),
        Gatehouse.Hosts.address?(value) do
      %Finding{
        rule: "host addresses",
        file: ".gatehouse.exs",
        line: n,
        message:
          "`host: \"#{value}\"` is an address; record it with " <>
            "`mix lagrange.loop hosts add NAME #{value} --dir PATH` and write `host: \"NAME\"` here"
      }
    end
  end
end
