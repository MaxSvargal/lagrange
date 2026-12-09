defmodule Mix.Tasks.Lagrange.Hosting.Wipe do
  use Lagrange.Boundary, top_level?: true
  @shortdoc "Counts, and with --yes removes, every tenant's work on a host"
  @moduledoc """
  Runs `Lagrange.Hosting.Wipe.main/1` on the host's serving node through
  `mix host.eval` (`hosting/FR-1960`): every project and site through the
  product's port, then every sandbox, workspace and store snapshot. Accounts,
  organizations and billing stay. Without `--yes` it prints the count per kind
  and removes nothing.

      mix lagrange.hosting.wipe [--host NAME] [--yes]

  From a release on the host itself:

      bin/<product> rpc 'Lagrange.Hosting.Wipe.main(yes: false)'
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: [yes: :boolean, host: :string])
    Mix.Task.run("host.eval", host(opts) ++ ["-e", code(opts[:yes] || false)])
  end

  @doc false
  def code(yes?), do: "Lagrange.Hosting.Wipe.main(yes: #{yes?})"

  defp host(opts), do: if(opts[:host], do: ["--host", opts[:host]], else: [])
end
