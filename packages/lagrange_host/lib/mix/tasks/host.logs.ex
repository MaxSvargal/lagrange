defmodule Mix.Tasks.Host.Logs do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Reads the host's journal over ssh"
  @moduledoc """
  Prints the platform host's journal.

      mix host.logs [UNIT] [--since WHEN] [--host NAME]

  `UNIT` limits the output to one systemd unit, `--since` to what the journal accepts
  (`1h ago`, `2026-10-27 08:00`).
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [since: :string, host: :string])
    root = File.cwd!()
    config = LagrangeHost.load(root)

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.logs: #{message}")
      end

    {exe, ssh_args} =
      case LagrangeHost.Logs.command(host.ssh, List.first(args), opts[:since]) do
        {:ok, command} -> command
        {:error, message} -> Mix.raise("host.logs: #{message}")
      end

    case System.cmd(exe, ssh_args, into: IO.stream(), stderr_to_stdout: true) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("host.logs: ssh exited #{status}")
    end
  end
end
