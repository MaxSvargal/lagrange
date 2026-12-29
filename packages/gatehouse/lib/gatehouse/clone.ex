defmodule Gatehouse.Clone do
  @moduledoc """
  A tree copy that shares blocks where the file system takes a clone, and the
  probe that says when it cannot (`coding-loop/FR-10237`, `coding-loop/FR-10238`).
  `copy/3` runs `priv/bin/gatehouse-clone-tree` (`testing/FR-2057`), which
  falls back to a plain copy; it never fails over the clone.
  `full_copy/2` probes a root once per BEAM with `cp --reflink=always` (`-c`
  on macOS) on a scratch file there. `with_checkout/2` runs a function on a
  throwaway clone of a checkout.
  """
  @moduledoc tier: :public

  alias Gatehouse.Executable

  @doc """
  Copies `from` to the absent `to`, whole or not at all and with its mtimes,
  a clone where `to`'s file system takes one. `flags: ["-H"]` follows a
  symlinked `from`; `opts[:cp]` is the path of the `cp` to run; `as: {account, cfg}`
  copies as that host account, whose files they become (`Gatehouse.Executable.as/3`).
  Returns the script's `{output, status}`.
  """
  @spec copy(Path.t(), Path.t(), keyword()) :: {String.t(), non_neg_integer()}
  def copy(from, to, opts \\ []) do
    script = Application.app_dir(:gatehouse, "priv/bin/gatehouse-clone-tree")
    args = (opts[:flags] || []) ++ [from, to]

    {cmd, args} =
      case opts[:as] do
        nil -> {script, args}
        {account, cfg} -> Executable.as(account, [script | args], cfg)
      end

    System.cmd(cmd, args, env: cp_env(opts[:cp]), stderr_to_stdout: true)
  end

  defp cp_env(cp) when is_binary(cp),
    do: [{"PATH", Path.dirname(cp) <> ":" <> System.get_env("PATH", "")}]

  defp cp_env(_none), do: []

  @doc """
  `nil` when a copy under `root` clones, or cannot be told; otherwise the
  finding `"copies are full copies on FSTYPE (ROOT)"`; `opts[:cp]` is the `cp`
  to run.
  """
  @spec full_copy(Path.t(), keyword()) :: String.t() | nil
  def full_copy(root, opts \\ []) do
    cp = opts[:cp] || Executable.command("cp")
    key = {__MODULE__, Path.expand(root), cp}

    case :persistent_term.get(key, :unprobed) do
      :unprobed ->
        result = probe(Path.expand(root), cp)
        :persistent_term.put(key, result)
        result

      result ->
        result
    end
  end

  @doc """
  Calls `fun` with a throwaway clone of the git checkout `root` and removes it
  after: the same refs, HEAD, index, configuration, hooks and working files,
  the uncommitted and untracked ones included, a copy of `_build` and a link
  to `deps`, whose real path the commands `fun` starts get as
  `MIX_DEPS_PATH` (`Gatehouse.Config.child_env/0`). No remote takes a push
  from it. `{:error, reason}` when git cannot make it.
  """
  @spec with_checkout(Path.t(), (Path.t() -> result)) :: result | {:error, String.t()}
        when result: term()
  def with_checkout(root, fun) do
    Gatehouse.TempPath.with_path("gatehouse-clone", fn dir ->
      with {:ok, prefix} <- git(root, ["rev-parse", "--show-prefix"]),
           {:ok, top} <- git(root, ["rev-parse", "--show-toplevel"]),
           {:ok, shared} <- git(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
           {:ok, index} <-
             git(root, ["rev-parse", "--path-format=absolute", "--git-path", "index"]),
           store = Path.join(dir, ".git"),
           {:ok, _} <- git(top, ["clone", "-q", "--shared", "--mirror", ".", store]),
           :ok <- settings(shared, store, prefix),
           :ok <- files(top, index, dir) do
        copy = Path.join(dir, prefix)
        :ok = Gatehouse.CommitGate.warm(root, copy)
        with_deps(Path.join([top, prefix, "deps"]), fn -> fun.(copy) end)
      end
    end)
  end

  # ⚠️ The directory by its real path, not the clone's link: a path dependency
  # of a dependency resolves the link, `mix` then sees two paths for one
  # package and reports every Hex package as not locked.
  defp with_deps(deps, fun) do
    if File.dir?(deps) do
      env = Map.put(Map.new(Gatehouse.Config.child_env()), "MIX_DEPS_PATH", deps)
      Gatehouse.Config.with_scoped(:env, env, fun)
    else
      fun.()
    end
  end

  defp settings(shared, store, prefix) do
    File.cp!(Path.join(shared, "config"), Path.join(store, "config"))
    File.rm_rf!(Path.join(store, "hooks"))
    hooks = Path.join(shared, "hooks")
    if File.dir?(hooks), do: File.cp_r!(hooks, Path.join(store, "hooks"))
    exclude = Path.join(store, "info/exclude")
    File.mkdir_p!(Path.dirname(exclude))
    kept = File.read(Path.join(shared, "info/exclude"))

    File.write!(exclude, [
      with({:ok, text} <- kept, do: text, else: (_ -> "")),
      "\n/#{prefix}_build\n/#{prefix}deps\n"
    ])

    git(store, ["config", "--unset", "core.worktree"])

    with {:ok, _} <- git(store, ["config", "core.bare", "false"]),
         {:ok, remotes} <- git(store, ["remote"]) do
      Enum.reduce_while(String.split(remotes), :ok, fn remote, :ok ->
        case git(store, ["config", "remote.#{remote}.pushurl", "/dev/null"]) do
          {:ok, _} -> {:cont, :ok}
          error -> {:halt, error}
        end
      end)
    end
  end

  defp files(top, index, dir) do
    if File.exists?(index), do: File.cp!(index, Path.join(dir, ".git/index"))

    with {:ok, _} <- git(dir, ["checkout-index", "-a", "-f", "-q"]),
         {:ok, changed} <-
           git(top, ["ls-files", "-z", "--modified", "--others", "--exclude-standard"]) do
      for path <- changed |> String.split(<<0>>, trim: true) |> Enum.uniq() do
        to = Path.join(dir, path)
        File.rm_rf!(to)
        File.mkdir_p!(Path.dirname(to))
        from = Path.join(top, path)
        if match?({:ok, _}, File.lstat(from)), do: {_, 0} = copy(from, to)
      end

      :ok
    end
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, "git #{hd(args)} failed in #{dir}: #{String.trim(out)}"}
    end
  end

  defp probe(root, cp) do
    flag = if match?({:unix, :darwin}, :os.type()), do: "-c", else: "--reflink=always"
    file = Path.join(root, ".gatehouse-clone-probe-#{Gatehouse.TempPath.unique()}")

    try do
      with :ok <- File.write(file, "probe\n"),
           {_, status} when status != 0 <-
             System.cmd(cp, [flag, file, file <> ".clone"], stderr_to_stdout: true) do
        "copies are full copies on #{fstype(root)} (#{root})"
      else
        {:error, _} -> nil
        {_, 0} -> nil
      end
    after
      File.rm(file)
      File.rm_rf(file <> ".clone")
    end
  end

  defp fstype(root) do
    with path when is_binary(path) <- Executable.find("findmnt"),
         {out, 0} <- System.cmd(path, ["-no", "FSTYPE", "-T", root], stderr_to_stdout: true),
         type when type != "" <- String.trim(out) do
      type
    else
      _ -> "a file system without reflink"
    end
  end
end
