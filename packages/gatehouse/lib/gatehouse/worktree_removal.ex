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
  """
  @moduledoc tier: :internal

  alias Gatehouse.Executable

  @spec remove(Path.t(), Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def remove(root, path, cfg) do
    foreign = foreign_files(path, cfg)
    accounts = Keyword.get(cfg, :accounts, [])
    {mine, stuck} = Enum.split_with(foreign, fn {_, owner} -> owner in accounts end)

    if stuck != [] do
      {:error, stuck}
    else
      failed = for {file, owner} <- mine, not as_owner(owner, file, cfg), do: {file, owner}

      with [] <- failed,
           :ok <- drop(root, path) do
        :ok
      else
        [_ | _] = failed -> {:error, failed}
        :error -> {:error, [{path, owner_of(path, cfg)}]}
      end
    end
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
    helper = Keyword.get(cfg, :helper, "/usr/local/bin/lagrange-as")
    args = [helper, owner, "rm", "-rf", "--", file]

    {cmd, argv} =
      case Keyword.get(cfg, :sudo, "sudo") do
        nil -> {helper, tl(args)}
        sudo -> {System.find_executable(sudo) || sudo, ["-n" | args]}
      end

    match?({_, 0}, System.cmd(cmd, argv, stderr_to_stdout: true))
  end

  # The paths under `path` its own account cannot remove: owned by another
  # uid, or inside a directory it cannot write, with their owners.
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
