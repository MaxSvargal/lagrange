defmodule Mix.Tasks.Host.Eval do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Evaluates Elixir in the host's serving release"
  @moduledoc """
  Sends an `.exs` file, or the expression after `-e`, to the host and evaluates it on the
  serving slot's node, as the serving account with the slot's environment, through
  `priv/bin/host-eval.sh` (`deployment/FR-313`). What it prints streams back here.

      mix host.eval FILE.exs [--host NAME] [--dry-run] [--json]
      mix host.eval -e EXPRESSION [--host NAME] [--dry-run] [--json]

  The code travels on the command's standard input, never its arguments, so no other
  account on either machine reads it from the process table and no argument limit bounds
  it. `--dry-run` prints the command and runs nothing. Exits 1 when the evaluation fails or
  no slot serves.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, args, _} =
      OptionParser.parse(argv,
        strict: [host: :string, eval: :string] ++ Report.switches(),
        aliases: [e: :eval]
      )

    root = File.cwd!()
    config = LagrangeHost.load(root)
    {name, code} = code(opts, args)
    command = LagrangeHost.host_command(config, :eval)

    if opts[:dry_run] do
      Report.dry_run(
        "host.eval",
        target(config, root, opts[:host]),
        [
          LagrangeHost.Remote.ssh(target(config, root, opts[:host]), command)
        ],
        opts
      )
    else
      remote = deps |> Keyword.put(:into, Report.stream(opts)) |> Keyword.put(:stdin, code)

      case LagrangeHost.Remote.run(config, root, opts[:host], command, remote) do
        {:ok, 0} ->
          Report.finish("host.eval", [Report.item("ok", "eval", name)], opts)

        {:ok, status} ->
          Report.finish(
            "host.eval",
            [Report.item("fail", "eval", "#{name} exited #{status}", "mix host.status")],
            opts
          )

        {:error, message} ->
          Mix.raise("host.eval: #{message}")
      end
    end
  end

  defp code(opts, args) do
    case {opts[:eval], args} do
      {nil, [file]} ->
        case File.read(file) do
          {:ok, code} -> {Path.basename(file), code}
          {:error, reason} -> Mix.raise("host.eval: #{file}: #{:file.format_error(reason)}")
        end

      {expression, []} when is_binary(expression) ->
        {"the expression", expression}

      _other ->
        Mix.raise("host.eval: name one .exs file, or pass -e EXPRESSION")
    end
  end

  defp target(config, root, host) do
    case LagrangeHost.Inventory.resolve(config, root, host) do
      {:ok, host} -> host.ssh
      {:error, message} -> Mix.raise("host.eval: #{message}")
    end
  end
end
