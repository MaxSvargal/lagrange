defmodule Mix.Tasks.Host.Converge do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Converges the product's host with the package's roles and its own"
  @moduledoc """
  Runs the product's playbook under its pinned Ansible, with the product's roles
  ahead of the package's on the roles path. The pinned collections are installed
  once per `requirements.yml`.

      mix host.converge [--check] [--host NAME] [-- ansible-playbook args]

  `--check` adds `--check --diff`. `--host` limits the run to one inventory host.
  Every other argument, and every argument after `--`, goes to `ansible-playbook`.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {own, extra} = Enum.split_while(argv, &(&1 != "--"))
    {opts, forwarded} = own_options(own, [], [])

    root = File.cwd!()
    config = LagrangeHost.load(root)
    limit = limit(config, root, opts[:host])
    LagrangeHost.Tools.ensure(config, root)

    {exe, args, cmd_opts} =
      LagrangeHost.converge(config, root,
        check: opts[:check],
        limit: limit,
        args: forwarded ++ Enum.drop(extra, 1)
      )

    case System.cmd(exe, args, [into: IO.stream()] ++ cmd_opts) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("host.converge: ansible-playbook exited #{status}")
    end
  end

  defp own_options([], opts, forwarded), do: {opts, Enum.reverse(forwarded)}

  defp own_options(["--check" | rest], opts, fwd),
    do: own_options(rest, [{:check, true} | opts], fwd)

  defp own_options(["--host", name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options(["--host=" <> name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options([arg | rest], opts, fwd), do: own_options(rest, opts, [arg | fwd])

  defp limit(_config, _root, nil), do: nil

  defp limit(config, root, name) do
    case LagrangeHost.Inventory.resolve(config, root, name) do
      {:ok, host} -> host.name
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end
  end
end
