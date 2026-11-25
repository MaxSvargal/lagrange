defmodule Gatehouse.CompiledApps do
  @moduledoc """
  The apps of a repository with their compiled modules, for a check that
  reads beams (`verification/FR-1249`, `verification/FR-1251`).
  """
  @moduledoc tier: :internal

  @type app :: %{dir: String.t(), name: String.t(), beams: [Path.t()]}

  @doc """
  The projects under `root` that `globs` match, each compiled under its
  directory's name; with no glob, the project itself, its `dir` `"."`.
  """
  @spec list(Path.t(), [String.t()]) :: [app()]
  def list(_root, []), do: [app(".", to_string(Mix.Project.config()[:app]))]

  def list(root, globs) do
    for mix <-
          Gatehouse.SourceRules.listed(root, Enum.map(globs, &(&1 <> "/mix.exs")), excluded: true),
        dir = Path.dirname(mix),
        do: app(dir, Path.basename(dir))
  end

  defp app(dir, name) do
    beams = Path.wildcard(Path.join([Mix.Project.build_path(), "lib", name, "ebin/*.beam"]))
    %{dir: dir, name: name, beams: beams}
  end
end
