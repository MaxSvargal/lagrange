defmodule Ops.PrepareDeps do
  @moduledoc """
  Brings a linked worktree's `deps/` to its `mix.lock` (`testing/FR-1045`,
  `testing/FR-1068`). Loaded by the root `mix.exs` before Mix loads any
  dependency path, and by `Ops.Lanes`, so it needs no dependency.
  """

  @doc """
  Clones each dependency directory the worktree at `root` lacks from the
  main checkout, copy-on-write where the disk has it, then runs
  `mix deps.get` in the gates' env, which fetches what is missing and
  replaces what does not match the lock. It writes the stamp of
  `testing/FR-1003` naming `deps.get` alone (`testing/FR-1069`) and skips
  all of it while a stamp for the lock names `deps.get` and `deps/` is a
  non-empty directory of the worktree's own. A `deps/` that links
  elsewhere is replaced by the worktree's own first, so its fetch reaches no
  other checkout. A failed `mix deps.get` raises, naming `root` and Mix's
  output. The main checkout is left to its own session hook.
  """
  def run(root, mix \\ "mix", env \\ []) do
    stamp = Path.join(root, "_build/gatehouse_prepared")
    key = lock_stamp(root)
    deps = Path.join(root, "deps")

    with main when main != nil <- main_checkout(root),
         false <- own_dir?(deps) and File.ls(deps) != {:ok, []} and fetched?(stamp, key) do
      unless own_dir?(deps), do: File.rm(deps)
      clone_missing_deps(Path.join(main, "deps"), deps)

      case System.cmd(mix, ["deps.get"],
             cd: root,
             env: deps_get_env() ++ env,
             stderr_to_stdout: true
           ) do
        {_, 0} ->
          File.mkdir_p!(Path.dirname(stamp))
          File.write!(stamp, key <> " deps.get\n")

        {output, _} ->
          tail = output |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")

          Mix.raise(
            "could not bring #{root}'s deps/ to its mix.lock: `mix deps.get` failed:\n" <> tail
          )
      end
    end

    :ok
  end

  @doc "The main checkout when `root` is the top of a linked worktree, else nil."
  def main_checkout(root) do
    with {out, 0} <-
           System.cmd("git", ["rev-parse", "--show-toplevel", "--git-common-dir"],
             cd: root,
             stderr_to_stdout: true
           ),
         [top, common] <- String.split(out, "\n", trim: true),
         true <- physical(top) == physical(root),
         main = Path.dirname(Path.expand(common, root)),
         true <- physical(main) != physical(root) do
      main
    else
      _ -> nil
    end
  end

  @doc "Copies `source` to `target` whole or not at all, copy-on-write where the disk has it."
  def clone(source, target) do
    partial =
      Path.join(
        Path.dirname(target),
        "../.seeding-#{System.pid()}-#{System.unique_integer([:positive])}-#{Path.basename(target)}"
      )

    with :ok <- copy(source, partial), do: File.rename(partial, target)
    File.rm_rf!(partial)
  end

  defp copy(source, target) do
    case System.cmd("cp", ["-c", "-p", "-R", source, target], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      _ ->
        File.rm_rf!(target)
        with {:ok, _} <- File.cp_r(source, target), do: :ok
    end
  end

  defp physical(dir) do
    case System.cmd("pwd", ["-P"], cd: dir) do
      {out, 0} -> String.trim(out)
      _ -> dir
    end
  end

  # A stamp of one line, `<key> <step>,...`, naming deps.get; a stamp with
  # deps or build path lines was prepared for another deps/.
  defp fetched?(stamp, key) do
    with {:ok, text} <- File.read(stamp),
         [line] <- String.split(text, "\n", trim: true),
         ^key <> " " <> steps <- line do
      "deps.get" in String.split(steps, ",")
    else
      _ -> false
    end
  end

  # The hook's stamp key: the lock's sha256 and the env the gates compile in.
  defp lock_stamp(root) do
    lock =
      case File.read(Path.join(root, "mix.lock")) do
        {:ok, text} -> text
        _ -> ""
      end

    Base.encode16(:crypto.hash(:sha256, lock), case: :lower) <> " test"
  end

  defp own_dir?(path), do: match?({:ok, %File.Stat{type: :directory}}, File.lstat(path))

  defp clone_missing_deps(from, to) do
    with {:ok, deps} <- File.ls(from) do
      File.mkdir_p!(to)

      for dep <- deps,
          File.dir?(Path.join(from, dep)),
          not File.exists?(Path.join(to, dep)),
          do: clone(Path.join(from, dep), Path.join(to, dep))
    end
  end

  # The worktree's own deps/, lock and build, whatever the calling lane set.
  defp deps_get_env do
    [{"MIX_ENV", "test"}] ++
      for name <- ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
          do: {name, nil}
  end
end
