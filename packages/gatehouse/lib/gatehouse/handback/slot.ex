defmodule Gatehouse.Handback.Slot do
  @moduledoc """
  Where a hand-back's trial tree lives (`prepare-a-worktree-once-per-lock`
  4.1). A lane whose git ignores `_build/` hands back at one fixed path,
  `_build/gatehouse_handback/trial`, and each ignored `_build/` of the trial
  tree waits in `_build/gatehouse_handback/builds` for the next run. Mix's
  manifests hold the tree's path, so a build kept at its path compiles only
  what changed, where a clone at a new path compiles every path dependency.

  A lock file holding the OS pid lets one run take the slot. A run that
  finds it held by a live process, or a lane whose git does not ignore the
  slot, gets a throwaway path under the system's temporary directory and no
  slot, so two preparations never share one build. The slot goes with the
  lane's worktree.
  """
  @moduledoc tier: :internal

  @name "gatehouse_handback"
  @index "builds.index"

  @typedoc "The slot's directory, or nil for a throwaway path."
  @type t :: Path.t() | nil

  @doc "The slot's directory name under the lane's `_build/`."
  @spec name() :: String.t()
  def name, do: @name

  @doc """
  Takes the slot of the lane at `root`: `{trial path, slot}`, or a throwaway
  path and nil when the slot is held or not ignored.
  """
  @spec take(Path.t()) :: {Path.t(), t()}
  def take(root) do
    slot = Path.join([root, "_build", @name])

    with true <- ignored?(root, slot),
         :ok <- File.mkdir_p(slot),
         :ok <- lock(Path.join(slot, "lock")) do
      {Path.join(slot, "trial"), slot}
    else
      _ -> {throwaway(), nil}
    end
  end

  @doc "Removes a trial tree an interrupted run left at `dir`."
  @spec clear(Path.t(), Path.t()) :: :ok
  def clear(root, dir) do
    if File.exists?(dir) do
      git(root, ["worktree", "remove", "--force", dir])
      File.rm_rf(dir)
    end

    git(root, ["worktree", "prune"])
    :ok
  end

  @doc "Moves the builds the last run parked back to their places in `dir`."
  @spec restore(t(), Path.t()) :: :ok
  def restore(nil, _dir), do: :ok

  def restore(slot, dir) do
    builds = Path.join(slot, "builds")

    for rel <- parked(slot),
        source = Path.join(builds, rel),
        target = Path.join(dir, rel),
        File.dir?(Path.dirname(target)),
        not File.exists?(target) do
      File.rename(source, target)
    end

    File.rm_rf(builds)
    File.rm(Path.join(slot, @index))
    :ok
  end

  @doc """
  Moves each `_build/` the git of `dir` ignores, at any depth, into the slot
  before the trial tree is removed.
  """
  @spec park(t(), Path.t()) :: :ok
  def park(nil, _dir), do: :ok

  def park(slot, dir) do
    builds = Path.join(slot, "builds")
    File.rm_rf(builds)

    moved =
      for rel <- ignored_builds(dir),
          source = Path.join(dir, rel),
          match?({:ok, %File.Stat{type: :directory}}, File.lstat(source)),
          target = Path.join(builds, rel),
          :ok == File.mkdir_p(Path.dirname(target)),
          :ok == File.rename(source, target),
          do: rel

    File.write!(Path.join(slot, @index), Enum.map_join(moved, "", &(&1 <> "\n")))
    :ok
  end

  @doc "Lets the next run take the slot."
  @spec release(t()) :: :ok
  def release(nil), do: :ok

  def release(slot) do
    with {:ok, names} <- File.ls(slot) do
      for "lock.stale-" <> _ = name <- names, do: File.rm(Path.join(slot, name))
    end

    File.rm(Path.join(slot, "lock"))
    :ok
  end

  defp parked(slot) do
    case File.read(Path.join(slot, @index)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp ignored_builds(dir) do
    case git(dir, ["ls-files", "--others", "--ignored", "--exclude-standard", "--directory"]) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            rel = String.trim_trailing(line, "/"),
            Path.basename(rel) == "_build",
            do: rel

      :error ->
        []
    end
  end

  defp throwaway do
    Gatehouse.TempPath.path("gatehouse-handback")
  end

  defp ignored?(root, path) do
    match?({_, 0}, System.cmd("git", ["check-ignore", "-q", path], cd: root))
  end

  @doc "Takes the lock file `path` for this OS process, or `:busy` while a live one holds it."
  @spec lock(Path.t(), boolean()) :: :ok | :busy
  def lock(path, retry? \\ true) do
    case File.open(path, [:write, :exclusive]) do
      {:ok, io} ->
        IO.write(io, System.pid())
        File.close(io)

      {:error, :eexist} when retry? ->
        # ⚠️ A lock whose process is gone is moved aside, so of two runs that find it stale
        # only the one whose rename lands retries.
        with {:ok, pid} <- File.read(path),
             false <- alive?(pid),
             :ok <- File.rename(path, "#{path}.stale-#{Gatehouse.TempPath.unique()}") do
          lock(path, false)
        else
          _ -> :busy
        end

      _busy ->
        :busy
    end
  end

  defp alive?(pid) do
    pid = String.trim(pid)
    pid =~ ~r/^\d+$/ and match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
