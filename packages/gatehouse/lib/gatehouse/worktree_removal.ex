defmodule Gatehouse.WorktreeRemoval do
  @moduledoc """
  Removes a worktree whole or not at all (`coding-loop/FR-352`). Before it
  goes, the files under it its own account cannot remove are listed: each
  one owned by an account of `accounts:` is removed as that account through
  `lagrange-as` (`deployment/FR-076`), never `sudo rm`; a file of any other
  owner, or a failed removal, keeps the worktree whole and is returned with
  its owner. A directory git does not list as a worktree is removed with
  the same rules (`testing/FR-1232`).

  Options: `:accounts`, `:helper`, `:sudo` (`nil` runs the helper directly)
  and `:owner_of` (a path's owner name, for tests).

  `unblock/3` serves a worktree git removes itself (`testing/FR-12283`):
  there a file of another account is in the way only where this account may
  not write its directory. It takes `:helper`, `:sudo`, `:owner_of` and, for
  tests, `:identity` (`{uid, gids}`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Executable

  @spec remove(Path.t(), Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def remove(root, path, cfg) do
    with :ok <- clear(path, cfg) do
      case drop(root, path) do
        :ok -> :ok
        :error -> {:error, [{path, owner_of(path, cfg)}]}
      end
    end
  end

  @doc """
  Removes the files under `path` its own account cannot remove, each as its
  owner of `accounts:`; when any has another owner, removes none and returns
  them all with their owners.
  """
  @spec clear(Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def clear(path, cfg) do
    foreign = foreign_files(path, cfg)
    accounts = Keyword.get(cfg, :accounts, [])

    case Enum.split_with(foreign, fn {_, owner} -> owner in accounts end) do
      {mine, []} ->
        case for {file, owner} <- mine, not as_owner(owner, file, cfg), do: {file, owner} do
          [] -> :ok
          failed -> {:error, failed}
        end

      {_mine, stuck} ->
        {:error, stuck}
    end
  end

  @doc """
  Empties the directories under `path` this account may not write, each as
  its owner, when all of them lie under `disposable`; else removes nothing
  and returns those outside with their owners.
  """
  @spec unblock(Path.t(), (-> [String.t()]), keyword()) ::
          :ok | {:error, [{Path.t(), String.t()}]}
  def unblock(path, disposable, cfg) do
    me = Keyword.get_lazy(cfg, :identity, &identity/0)

    case blocked(path, me) do
      [] ->
        :ok

      found ->
        roots = Enum.map(disposable.(), &Path.join(path, &1))

        case Enum.reject(found, fn {dir, _names} -> within?(dir, roots) end) do
          [] -> empty(path, found, me, cfg)
          outside -> {:error, for({dir, _names} <- outside, do: {dir, owner_of(dir, cfg)})}
        end
    end
  end

  # `found` is deepest first, so an emptied directory can leave its parent.
  defp empty(path, found, me, cfg) do
    Enum.each(found, fn {dir, names} ->
      argv = ["rm", "-rf", "--" | Enum.map(names, &Path.join(dir, &1))]
      {cmd, argv} = Executable.as(owner_of(dir, cfg), argv, cfg)
      System.cmd(cmd, argv, stderr_to_stdout: true)
    end)

    case blocked(path, me) do
      [] -> :ok
      left -> {:error, for({dir, _names} <- left, do: {dir, owner_of(dir, cfg)})}
    end
  end

  defp within?(dir, roots),
    do: Enum.any?(roots, &(dir == &1 or String.starts_with?(dir, &1 <> "/")))

  # The non-empty directories `me` may not write, children before parents.
  defp blocked(dir, {_uid, _gids} = me) do
    case File.ls(dir) do
      {:ok, []} ->
        []

      {:ok, names} ->
        below =
          Enum.flat_map(names, fn name ->
            child = Path.join(dir, name)

            case File.lstat(child) do
              {:ok, %{type: :directory}} -> blocked(child, me)
              _ -> []
            end
          end)

        if may_write?(dir, me), do: below, else: below ++ [{dir, names}]

      {:error, _} ->
        [{dir, []}]
    end
  end

  defp may_write?(dir, {uid, gids}) do
    case File.lstat(dir) do
      {:ok, %{uid: ^uid, mode: mode}} ->
        Bitwise.band(mode, 0o200) != 0

      {:ok, %{gid: gid, mode: mode}} ->
        Bitwise.band(mode, if(gid in gids, do: 0o020, else: 0o002)) != 0

      _ ->
        false
    end
  end

  defp identity do
    {uid, 0} = System.cmd("id", ["-u"])
    {gids, 0} = System.cmd("id", ["-G"])

    {String.to_integer(String.trim(uid)),
     gids |> String.split() |> Enum.map(&String.to_integer/1)}
  end

  defp drop(root, path) do
    if registered?(root, path) do
      case System.cmd(
             Executable.command("git"),
             ["-C", root, "worktree", "remove", "--force", path],
             stderr_to_stdout: true
           ) do
        {_, 0} -> :ok
        _ -> :error
      end
    else
      case File.rm_rf(path) do
        {:ok, _} -> :ok
        _ -> :error
      end
    end
  end

  defp registered?(root, path) do
    case System.cmd(Executable.command("git"), ["-C", root, "worktree", "list", "--porcelain"],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.contains?(out, "worktree #{path}\n")
      _ -> false
    end
  end

  defp as_owner(owner, file, cfg) do
    {cmd, argv} = Executable.as(owner, ["rm", "-rf", "--", file], cfg)
    match?({_, 0}, System.cmd(cmd, argv, stderr_to_stdout: true))
  end

  defp foreign_files(path, cfg) do
    me = my_uid()
    walk(path, me, cfg, true) |> Enum.reverse()
  end

  defp walk(dir, me, cfg, top?) do
    case File.ls(dir) do
      {:ok, names} ->
        writable? = writable?(dir, me)

        for name <- names, not (top? and name == ".git"), reduce: [] do
          acc ->
            file = Path.join(dir, name)

            case File.lstat(file) do
              {:ok, %{uid: uid}} when uid != me ->
                [{file, owner_of(file, cfg)} | acc]

              {:ok, %{type: :directory}} ->
                sub = walk(file, me, cfg, false)
                if writable?, do: sub ++ acc, else: sub ++ [{file, owner_of(file, cfg)} | acc]

              {:ok, _} ->
                if writable?, do: acc, else: [{file, owner_of(file, cfg)} | acc]

              {:error, _} ->
                acc
            end
        end

      {:error, _} ->
        [{dir, owner_of(dir, cfg)}]
    end
  end

  defp writable?(dir, me) do
    case File.lstat(dir) do
      {:ok, %{uid: ^me, mode: mode}} -> Bitwise.band(mode, 0o200) != 0
      _ -> false
    end
  end

  defp my_uid do
    {out, 0} = System.cmd("id", ["-u"])
    String.to_integer(String.trim(out))
  end

  defp owner_of(path, cfg) do
    case Keyword.get(cfg, :owner_of) do
      fun when is_function(fun, 1) ->
        fun.(path)

      _ ->
        with {:ok, %{uid: uid}} <- File.lstat(path),
             {name, 0} <- System.cmd("id", ["-nu", to_string(uid)], stderr_to_stdout: true) do
          String.trim(name)
        else
          _ -> "unknown"
        end
    end
  end
end
