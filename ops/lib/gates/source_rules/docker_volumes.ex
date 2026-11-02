defmodule Ops.Gates.SourceRules.DockerVolumes do
  @moduledoc """
  A `docker rm` takes the container's anonymous volumes with it
  (`testing/FR-933`). `--rm` does not help when the removal beats the exit, and
  every Postgres image declares a volume.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @globs [
    "ops/lib/**/*.ex",
    "ops/scripts/**/*.sh",
    "packages/*/lib/**/*.ex",
    "packages/*/priv/**/*.sh"
  ]
  @removal ~r/^\s*docker\s+(?:container\s+)?rm\b(?![^\n]*\s-[a-z]*v)|(?:"docker",\s*|docker\()\[\s*"rm"(?![^\]]*"-v")/m

  @impl true
  def rules do
    [
      forbids(
        "docker_rm_keeps_volumes",
        @globs,
        re(@removal),
        "removes a container and keeps its anonymous volumes: add `-v` (`testing/FR-933`)"
      )
    ]
  end
end
