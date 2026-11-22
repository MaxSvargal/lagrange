defmodule Lagrange.Platform.Release.Steps do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The `mix release` steps every product takes from the kernel
  (`deployment/FR-517`): the `COMMIT` that `Lagrange.Platform.Release.commit/1`
  reads, and the release without its seeds.

      releases: [shop: [steps: [:assemble, &Lagrange.Platform.Release.Steps.strip_seeds/1,
                               &Lagrange.Platform.Release.Steps.write_commit/1]]]
  """
  @moduledoc tier: :public

  @git_env [{"GIT_DIR", nil}, {"GIT_WORK_TREE", nil}, {"GIT_INDEX_FILE", nil}]

  @doc """
  Writes `COMMIT`: `LAGRANGE_RELEASE_COMMIT` when set and non-empty, else
  `git rev-parse HEAD` in `root`, else `unknown`.
  """
  @spec write_commit(Mix.Release.t(), Path.t()) :: Mix.Release.t()
  def write_commit(release, root \\ File.cwd!()) do
    commit =
      case Lagrange.Env.get("LAGRANGE_RELEASE_COMMIT", "") do
        "" -> checkout(root)
        commit -> commit
      end

    File.write!(Path.join(release.path, "COMMIT"), commit <> "\n")
    release
  end

  defp checkout(root) do
    with git when is_binary(git) <- System.find_executable("git"),
         {sha, 0} <-
           System.cmd(git, ["rev-parse", "HEAD"], cd: root, env: @git_env, stderr_to_stdout: true) do
      String.trim(sha)
    else
      _ -> "unknown"
    end
  end

  @doc "Removes every `lib/*/priv/repo/seeds.exs` from the release."
  @spec strip_seeds(Mix.Release.t()) :: Mix.Release.t()
  def strip_seeds(release) do
    for seeds <- Path.wildcard(Path.join(release.path, "lib/*/priv/repo/seeds.exs")),
        do: File.rm!(seeds)

    release
  end
end
