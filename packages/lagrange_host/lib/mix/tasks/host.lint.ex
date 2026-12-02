defmodule Mix.Tasks.Host.Lint do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Runs ansible-lint over the playbook and roles the converge runs"
  @moduledoc """
  Lints the product's playbook with the pinned ansible-lint, the roles path and collections
  `mix host.converge` hands Ansible, and the product's `.ansible-lint` when present. Each
  finding is printed as `file:line: rule: message`, and any finding fails the task
  (`deployment/FR-281`).

      mix host.lint
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    root = File.cwd!()
    {cmd, args, opts} = LagrangeHost.lint(LagrangeHost.load(root), root)
    {out, status} = System.cmd(cmd, args, opts)
    Mix.shell().info(out)
    if status != 0, do: Mix.raise("host.lint: ansible-lint exited #{status}")
  end
end
