if Mix.env() == :test do
  defmodule Lagrange.Hosting.Suite.SandboxReaper do
    @moduledoc """
    Removes the sandbox containers earlier runs of this worktree left behind
    (`testing/FR-922`): a beam killed at the shell never reaches `on_exit`, and the Docker
    daemon outlives it.

    A container goes only if `Lagrange.Hosting.Suite.RunMark` holds its sandbox id for a
    run that has exited. A developer's sandboxes, a concurrent run's and another worktree's
    carry the same `ex_sandbox` labels and no such mark.
    """

    alias Lagrange.Hosting.Suite.RunMark

    @label "ex_sandbox.mechanism=docker"
    @listing ~s({{.Label "ex_sandbox.sandbox_id"}} {{.ID}})

    @doc """
    Removes the containers an exited run of this worktree left and returns the ids removed.
    Answers `[]` where `docker` is absent or unwell, and never raises: a run must not fail
    over a courtesy at its start. A mark goes once nothing it names is left.

    Options:

      * `:marks` - the directory of marks, default `RunMark.dir(:container)`.
      * `:runner` - a `System.cmd/3`. Supplying one skips the executable check.
    """
    @spec reap_stale!(keyword()) :: [String.t()]
    def reap_stale!(opts \\ []) do
      :ok = RunMark.attach()

      case RunMark.abandoned(Keyword.get_lazy(opts, :marks, fn -> RunMark.dir(:container) end)) do
        [] -> []
        abandoned -> reap(abandoned, Keyword.get(opts, :runner))
      end
    catch
      _kind, _reason -> []
    end

    defp reap(abandoned, nil) do
      if System.find_executable("docker"), do: reap(abandoned, &System.cmd/3), else: []
    end

    defp reap(abandoned, run) do
      case docker(["ps", "-a", "--filter", "label=#{@label}", "--format", @listing], run) do
        {:ok, listing} -> Enum.flat_map(abandoned, &settle(&1, held(listing), run))
        :error -> []
      end
    end

    defp held(listing) do
      for line <- String.split(listing, "\n", trim: true),
          [sandbox_id, container] <- [String.split(line)],
          into: %{},
          do: {sandbox_id, container}
    end

    defp settle({mark, sandbox_ids}, held, run) do
      leaked = for id <- sandbox_ids, container = held[id], do: container
      removed = Enum.filter(leaked, &remove(&1, run))
      if length(removed) == length(leaked), do: File.rm(mark)
      removed
    end

    defp remove(id, run), do: match?({:ok, _}, docker(["rm", "--force", id], run))

    defp docker(args, run) do
      case run.("docker", args, stderr_to_stdout: true) do
        {output, 0} -> {:ok, output}
        _ -> :error
      end
    rescue
      _ -> :error
    end
  end
end
