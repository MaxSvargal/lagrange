defmodule Mix.Tasks.Host.Converge do
  use Boundary, classify_to: AxonnHost
  @shortdoc "Converges the product's host with the package's roles and its own"
  @moduledoc """
  Runs the product's playbook under its pinned Ansible, with the product's roles
  ahead of the package's on the roles path.

      mix host.converge [--check] [-- ansible-playbook args]

  `--check` adds `--check --diff`. Arguments after `--` go to `ansible-playbook`.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {own, extra} = Enum.split_while(argv, &(&1 != "--"))
    {opts, _, _} = OptionParser.parse(own, strict: [check: :boolean])

    root = File.cwd!()
    config = AxonnHost.load(root)

    {exe, args, cmd_opts} =
      AxonnHost.converge(config, root, check: opts[:check], args: Enum.drop(extra, 1))

    case System.cmd(exe, args, [into: IO.stream()] ++ cmd_opts) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("host.converge: ansible-playbook exited #{status}")
    end
  end
end
