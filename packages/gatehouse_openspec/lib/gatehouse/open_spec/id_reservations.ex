defmodule Gatehouse.OpenSpec.IdReservations do
  @moduledoc """
  The ids `mix gatehouse.openspec.id_next` has printed and no branch has
  declared yet (`verification/FR-1105`): `gatehouse/ids.tsv` under the
  checkout's common git directory, beside the catch ledger, which every
  worktree of one clone shares and nothing commits. A row is id, branch,
  worktree and time.

  `reserve/3` reads and writes the file under an exclusive lock,
  `ids.tsv.lock`, so concurrent callers in different worktrees see each
  other's rows. A reservation ends on its own: when its id is declared on
  the base branch (`Gatehouse.Base.ref/1`), or when its branch no longer
  exists (for a detached HEAD, when its worktree no longer exists). The file
  is the local cache of the claims on the shared remote
  (`Gatehouse.OpenSpec.IdClaims`, `verification/FR-1158`).
  """
  @moduledoc tier: :public

  @wait_ms 5_000
  @stale_s 60

  @type row :: %{id: String.t(), branch: String.t(), worktree: Path.t(), time: String.t()}

  # The reservation file's absolute path for the checkout at `root`, or nil outside git.
  @spec path(Path.t()) :: Path.t() | nil
  defp path(root) do
    case Gatehouse.Catches.path(root) do
      nil -> nil
      ledger -> Path.join(Path.dirname(ledger), "ids.tsv")
    end
  end

  @doc """
  The reservations still standing for the checkout at `root`, read without
  the lock and without writing; `dir` is the OpenSpec root.
  """
  @spec live(Path.t(), String.t()) :: [row()]
  def live(root, dir) do
    case path(root) do
      nil ->
        []

      path ->
        case read(path) do
          [] -> []
          rows -> standing(rows, root, declared_on_base(root, dir))
        end
    end
  end

  @doc """
  Under the lock: reads the standing reservations, asks `allocate` for ids
  given them, and records each id it answers for the current branch and
  worktree of `root`. An `{:error, message}` from `allocate`, a lock not
  had within #{div(@wait_ms, 1000)} s or a failed write records nothing.
  Outside git it allocates without recording.
  """
  @spec reserve(Path.t(), String.t(), ([row()] -> {:ok, [String.t()]} | {:error, String.t()})) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def reserve(root, dir, allocate) do
    case path(root) do
      nil ->
        allocate.([])

      path ->
        declared = declared_on_base(root, dir)

        with :ok <- File.mkdir_p(Path.dirname(path)) |> posix(path) do
          locked(path <> ".lock", deadline(), fn ->
            reserve_locked(path, root, declared, allocate)
          end)
        end
    end
  end

  defp reserve_locked(path, root, declared, allocate) do
    rows = path |> read() |> standing(root, declared)

    with {:ok, ids} <- allocate.(rows),
         fresh = ids -- Enum.map(rows, & &1.id),
         :ok <- write(path, rows ++ new_rows(root, fresh)) do
      {:ok, ids}
    end
  end

  @doc "The current branch of `root`, or `HEAD` when detached."
  @spec branch(Path.t()) :: String.t()
  def branch(root), do: git(root, ~w(symbolic-ref --short -q HEAD)) || "HEAD"

  defp new_rows(root, ids) do
    branch = branch(root)
    time = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    for id <- ids, do: %{id: id, branch: branch, worktree: Path.expand(root), time: time}
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [id, branch, worktree, time] <- [String.split(line, "\t")],
            do: %{id: id, branch: branch, worktree: worktree, time: time}

      {:error, _} ->
        []
    end
  end

  # Written whole through a rename, so a reader without the lock never
  # sees half a file.
  defp write(path, rows) do
    text =
      for r <- rows, into: "", do: Enum.join([r.id, r.branch, r.worktree, r.time], "\t") <> "\n"

    tmp = "#{path}.#{System.pid()}.tmp"

    with :ok <- File.write(tmp, text) |> posix(tmp),
         :ok <- File.rename(tmp, path) |> posix(path) do
      :ok
    else
      error ->
        File.rm(tmp)
        error
    end
  end

  defp standing([], _root, _declared), do: []

  defp standing(rows, root, declared) do
    branches =
      (git(root, ["for-each-ref", "--format=%(refname:short)", "refs/heads"]) || "")
      |> String.split("\n", trim: true)
      |> MapSet.new()

    Enum.filter(rows, fn row ->
      not MapSet.member?(declared, number(row.id)) and
        if(row.branch == "HEAD",
          do: File.dir?(row.worktree),
          else: MapSet.member?(branches, row.branch)
        )
    end)
  end

  @doc """
  The `{namespace, number}` of each requirement heading declared on the
  base branch under `dir`; empty when the base names no commit.
  """
  @spec declared_on_base(Path.t(), String.t()) :: MapSet.t({String.t(), integer()})
  def declared_on_base(root, dir) do
    ref = Gatehouse.Base.ref(root)
    args = ["grep", "-h", "-E", "^###[[:space:]]+Requirement:", ref, "--", "#{dir}/*spec.md"]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        ~r/(?<![a-z0-9-])[a-z][a-z0-9-]*\/FR-[0-9]+/
        |> Regex.scan(out)
        |> MapSet.new(fn [id] -> number(id) end)

      _ ->
        MapSet.new()
    end
  end

  @doc "`{namespace, number}` of an id such as `verification/FR-011`."
  @spec number(String.t()) :: {String.t(), integer()} | nil
  def number(id) do
    with [ns, n] <- String.split(id, "/FR-"),
         {n, ""} <- Integer.parse(n) do
      {ns, n}
    else
      _ -> nil
    end
  end

  defp deadline, do: System.monotonic_time(:millisecond) + @wait_ms

  defp locked(lock, deadline, fun) do
    case File.open(lock, [:write, :exclusive]) do
      {:ok, io} ->
        IO.write(io, "#{System.pid()}\n")
        File.close(io)

        try do
          fun.()
        after
          File.rm(lock)
        end

      {:error, :eexist} ->
        cond do
          stale?(lock) ->
            File.rm(lock)
            locked(lock, deadline, fun)

          System.monotonic_time(:millisecond) > deadline ->
            {:error,
             "#{lock} has been held for #{div(@wait_ms, 1000)} s; another id_next is running, or remove the file if none is"}

          true ->
            Process.sleep(10 + :rand.uniform(20))
            locked(lock, deadline, fun)
        end

      {:error, reason} ->
        {:error, "#{lock}: #{:file.format_error(reason)}"}
    end
  end

  defp stale?(lock) do
    case File.stat(lock, time: :posix) do
      {:ok, %{mtime: mtime}} -> System.os_time(:second) - mtime > @stale_s
      {:error, _} -> false
    end
  end

  defp posix(:ok, _path), do: :ok
  defp posix({:error, reason}, path), do: {:error, "#{path}: #{:file.format_error(reason)}"}

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end
end
