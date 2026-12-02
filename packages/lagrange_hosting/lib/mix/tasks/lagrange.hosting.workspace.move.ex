defmodule Mix.Tasks.Lagrange.Hosting.Workspace.Move do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @shortdoc "Moves a stopped workspace to another gateway, verified"
  @moduledoc """
  Moves a workspace to another gateway's disk (`sandbox/FR-1561`, design D7):
  refused while its sandbox runs or an agent turn holds it; a start during
  the move waits; the new home is recorded only once both copies' manifests
  and git history agree; the old copy stays as `<root>.moved-<date>` until
  `mix lagrange.hosting.workspace.prune` removes it.

      mix lagrange.hosting.workspace.move WORKSPACE --to GATEWAY [--host NAME]
      mix lagrange.hosting.workspace.move --from GATEWAY --to GATEWAY [--idle-only] [--host NAME]

  `WORKSPACE` is `<tenant>/workspaces/<environment>`; a gateway is named by
  its id, node name or launch target. The batch form moves every workspace
  homed on `--from`, four at a time; `--idle-only` reports a workspace in use
  as skipped rather than failed.

  The gateways' links live on the serving node, so this runs
  `Lagrange.Hosting.Beam.WorkspaceMove` there through `mix host.eval`.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {host, rest} = split_host(argv, [], [])
    Mix.Task.run("host.eval", host ++ ["-e", code(rest)])
  end

  @doc false
  def code(argv), do: "Lagrange.Hosting.Beam.WorkspaceMove.main(#{inspect(argv)})"

  defp split_host(["--host", name | rest], _host, acc),
    do: split_host(rest, ["--host", name], acc)

  defp split_host([arg | rest], host, acc), do: split_host(rest, host, [arg | acc])
  defp split_host([], host, acc), do: {host, Enum.reverse(acc)}
end
