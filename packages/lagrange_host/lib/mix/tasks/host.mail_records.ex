defmodule Mix.Tasks.Host.MailRecords do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Prints and checks the DNS records each mail domain needs"
  @moduledoc """
  Prints, for each mail domain of the host, the SPF mechanism, the DKIM record holding the
  host's public key, a starting DMARC record when DNS has none and the reverse name of each
  address, then names each record DNS lacks or holds differently (`deployment/FR-365`).

      mix host.mail_records [--host NAME]

  Exits 1 when any record is missing or differs. Changes nothing on the host or in DNS.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _} = OptionParser.parse(argv, strict: [host: :string])
    root = File.cwd!()

    case LagrangeHost.MailRecords.check(LagrangeHost.load(root), root, host: opts[:host]) do
      {:ok, lines, []} ->
        Enum.each(lines, fn line -> Mix.shell().info(line) end)
        Mix.shell().info("DNS holds every record.")

      {:ok, lines, failures} ->
        Enum.each(lines, fn line -> Mix.shell().info(line) end)
        Enum.each(failures, fn line -> Mix.shell().error(line) end)
        exit({:shutdown, 1})

      {:error, message} ->
        Mix.raise("host.mail_records: #{message}")
    end
  end
end
