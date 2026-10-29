defmodule Mix.Tasks.Lagrange.Host.Playbook do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Writes the product's host playbook from its extensions"

  @moduledoc """
  Writes the product's `site.yml` and `group_vars/all/extensions.yml` beside it from the
  extensions the product registers (`deployment/FR-095`): the kernel's roles, each registered
  extension's, each library's, then the product's own from its `roles.exs`.

      mix lagrange.host.playbook [--check]

  `--check` writes nothing and exits non-zero naming each file that differs, with its diff.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: [check: :boolean])
    Mix.Task.run("app.config")

    root = File.cwd!()
    config = LagrangeHost.load(root)
    registered = Enum.map(Lagrange.Platform.Application.extensions(), &elem(&1, 0))
    files = LagrangeHost.Playbook.derive(config, root, registered)
    dir = LagrangeHost.Playbook.dir(config, root)

    if opts[:check], do: check(dir, files), else: LagrangeHost.Playbook.write(dir, files)
  end

  defp check(dir, files) do
    case LagrangeHost.Playbook.drift(dir, files) do
      [] ->
        Mix.shell().info("lagrange.host.playbook: up to date")

      drifted ->
        for {path, diff} <- drifted,
            do: Mix.shell().error("#{Path.join(dir, path)} differs from its derivation\n#{diff}")

        Mix.raise(
          "lagrange.host.playbook: run `mix lagrange.host.playbook` to rewrite " <>
            Enum.map_join(drifted, ", ", &elem(&1, 0))
        )
    end
  end
end
