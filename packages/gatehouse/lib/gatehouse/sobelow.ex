defmodule Gatehouse.Sobelow do
  @moduledoc """
  Scans each project against its own `.sobelow-skips`, from the project root,
  which needs `:sobelow` in the root's dependencies or an umbrella app's. The
  projects are the Mix projects under the globs of `sobelow: [projects:]` in
  `.gatehouse.exs`; none scans nothing.
  """

  alias Gatehouse.Config

  @doc "Runs the scans side by side and raises with the report of each that fails."
  @spec run([String.t()], Path.t()) :: :ok
  def run(argv, root \\ Config.root()) do
    projects = projects(root)

    failures =
      projects
      |> Gatehouse.Tests.Lanes.side_by_side("sobelow", fn dir ->
        {output, status} =
          System.cmd(
            "mix",
            ["sobelow", "--skip", "--exit", "medium", "--root", dir, "--threshold", "medium"] ++
              argv,
            cd: root,
            stderr_to_stdout: true
          )

        {Path.relative_to(dir, root), status, output}
      end)
      |> Enum.flat_map(fn
        {_project, 0, _output} -> []
        {project, _status, output} -> ["#{project}:\n#{output}"]
      end)

    case failures do
      [] -> Mix.shell().info("sobelow: #{length(projects)} projects clean")
      reports -> Mix.raise("sobelow report:\n" <> Enum.join(reports, "\n"))
    end
  end

  defp projects(root) do
    for glob <- List.wrap(Keyword.get(Config.section(:sobelow, root), :projects, [])),
        mix <- Path.wildcard(Path.join([root, glob, "mix.exs"])),
        uniq: true,
        do: Path.dirname(mix)
  end
end
