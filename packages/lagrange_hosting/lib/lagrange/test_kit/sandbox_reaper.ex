if Mix.env() == :test do
  defmodule Lagrange.Hosting.Suite.SandboxReaper do
    @moduledoc """
    Removes sandbox containers an earlier test run left behind (`testing/FR-922`):
    a beam killed at the shell never reaches `on_exit`, and the Docker daemon
    outlives it.

    A container goes only if `ex_sandbox`'s Docker mechanism labelled it and a
    mount is under `System.tmp_dir!/0` or the storage root, because a developer's
    own sandboxes carry the same label. The age floor keeps a concurrent run's
    containers out.
    """

    @label "ex_sandbox.mechanism=docker"
    @default_older_than_seconds 2 * 60 * 60

    @doc """
    Removes stale test sandbox containers and returns the ids removed. Answers
    `[]` where `docker` is absent or unwell, and never raises: a run must not fail
    over a courtesy at its start.

    Options:

      * `:older_than_seconds` - the age floor, default two hours. A container
        whose every scratch mount is gone from disk goes at any age.
      * `:storage_root` - default `Lagrange.Storage.Filesystem.root/0`.
      * `:runner` - a `System.cmd/3`. Supplying one skips the executable check.
      * `:exists?` - the check for a mount source on disk, default `File.exists?/1`.
    """
    @spec reap_stale!(keyword()) :: [String.t()]
    def reap_stale!(opts \\ []) do
      older_than = Keyword.get(opts, :older_than_seconds, @default_older_than_seconds)
      exists? = Keyword.get(opts, :exists?, &File.exists?/1)

      roots =
        scratch_roots(Keyword.get_lazy(opts, :storage_root, &Lagrange.Storage.Filesystem.root/0))

      case Keyword.get(opts, :runner) do
        nil -> if docker?(), do: sweep(&System.cmd/3, older_than, exists?, roots), else: []
        runner -> sweep(runner, older_than, exists?, roots)
      end
    end

    defp sweep(run, older_than, exists?, roots) do
      now = DateTime.utc_now()

      run
      |> candidates()
      |> Enum.filter(&reapable?(&1, now, older_than, exists?, roots, run))
      |> Enum.filter(&remove(&1, run))
    end

    defp docker?, do: not is_nil(System.find_executable("docker"))

    defp candidates(run) do
      case docker(["ps", "-aq", "--filter", "label=#{@label}"], run) do
        {:ok, output} -> output |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)
        :error -> []
      end
    end

    defp reapable?(id, now, older_than, exists?, roots, run) do
      with {:ok, output} <- docker(["inspect", "--format", inspect_format(), id], run),
           [created | mounts] <- output |> String.trim() |> String.split("\n", trim: true),
           {:ok, created_at, _offset} <- DateTime.from_iso8601(String.trim(created)),
           [_ | _] = scratch <-
             mounts |> Enum.map(&String.trim/1) |> Enum.filter(&scratch?(&1, roots)) do
        DateTime.diff(now, created_at) >= older_than or not Enum.any?(scratch, exists?)
      else
        _ -> false
      end
    end

    # A daemon reports `/var/folders/...` where `tmp_dir!/0` may answer the macOS
    # `/private/var/...`, or the other way round, so each root counts in both spellings.
    defp scratch_roots(storage_root) do
      for root <- [System.tmp_dir!(), storage_root],
          is_binary(root),
          bare = root |> String.trim_trailing("/") |> String.replace_prefix("/private", ""),
          bare != "",
          spelling <- [bare, "/private" <> bare],
          do: spelling <> "/"
    end

    defp scratch?(source, roots), do: String.starts_with?(source, roots)

    defp inspect_format, do: "{{.Created}}{{range .Mounts}}\n{{.Source}}{{end}}"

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
