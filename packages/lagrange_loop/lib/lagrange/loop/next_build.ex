defmodule Lagrange.Loop.NextBuild do
  @moduledoc """
  The next build of the watch's checkout, made beside the running one
  (`coding-loop/FR-741`, `coding-loop/FR-742`). A process of the watch checks
  the wanted commit out in a detached worktree in the checkout's git
  directory, runs `mix deps.get`, the runtime copy's build
  (`Lagrange.Loop.Runtime.prepare/3`) and `mix compile` there, and stamps it,
  while the watch ticks on. `swap/1` then exchanges `deps/` and `_build/` of
  the two trees by rename, so the next preparation starts from the build
  before. The stamps are `deps/.lagrange-lock`, the sha256 of the `mix.lock`
  the deps were fetched for, and `_build/.lagrange-commit`, the commit built.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Pin, ProductBuild, Runtime, Warm}

  @lock "deps/.lagrange-lock"
  @built "_build/.lagrange-commit"

  @doc "The commit `root`'s `_build/` was built at, or nil."
  @spec built(Path.t()) :: String.t() | nil
  def built(root), do: read(root, @built)

  @doc "Whether `root`'s deps or build are stamped for another lock or commit than its checkout holds."
  @spec behind?(Path.t()) :: boolean()
  def behind?(root),
    do: refetch?(root) or built(root) not in [nil, Git.commit(root, "HEAD")]

  @doc "Whether `root`'s deps are stamped for another `mix.lock` than its own."
  @spec refetch?(Path.t()) :: boolean()
  def refetch?(root), do: read(root, @lock) not in [nil, sha(root)]

  @doc "Stamps `root`'s deps as fetched for its `mix.lock`, or, with `false`, as fetched for none."
  @spec fetched(Path.t(), boolean()) :: :ok
  def fetched(root, fetched? \\ true) do
    if lock = sha(root), do: write(root, @lock, if(fetched?, do: lock, else: "none"))
    :ok
  end

  @doc "Stamps `root`'s deps and `_build/` as those of its `HEAD`."
  @spec stamp(Path.t()) :: :ok
  def stamp(root) do
    fetched(root)
    write(root, @built, Git.commit(root, "HEAD"))
  end

  @doc """
  Asks for `target`'s build beside `root`: `{:ready, commit}` with the commit
  `swap/1` would bring, `target` or one before it with its `mix.lock`;
  `:preparing` while it is made; `{:error, output}` when it failed. A newer
  target with another `mix.lock` stops the preparation under way and starts its
  own. A failed one is made again at the next call, one a compiler error stopped
  only for another target. `opts`: `:deps_get` (`fn dir -> :ok | {:error,
  output} end`), `:cmd` and `:elixir_lib` as in `ProductBuild.ensure/2`, and
  `:runtime`, the options of `Runtime.switch/2`.
  """
  @spec want(Path.t(), String.t(), keyword()) ::
          {:ready, String.t()} | :preparing | {:error, String.t()}
  def want(root, target, opts) do
    case polled(root) do
      {:running, at, _pid, _ref} = run ->
        if keep?(root, at, target) do
          :preparing
        else
          stop(run)
          start(root, target, opts)
        end

      {:failed, ^target, out, :new} ->
        Process.put({__MODULE__, root}, {:failed, target, out, :told})
        {:error, out}

      {:failed, ^target, out, :compiler} ->
        {:error, out}

      _ ->
        if commit = ready(root, target), do: {:ready, commit}, else: start(root, target, opts)
    end
  end

  defp polled(root) do
    case Process.get({__MODULE__, root}) do
      {:running, target, _pid, ref} = run ->
        receive do
          {:DOWN, ^ref, :process, _, reason} -> ended(root, target, reason)
        after
          0 -> run
        end

      state ->
        state
    end
  end

  defp ended(root, target, reason) do
    state =
      case reason do
        {:next, :ok} -> nil
        {:next, {:error, out}} -> {:failed, target, out, :new}
        {:next, {:error, out, true}} -> {:failed, target, out, :compiler}
        {:next, {:error, out, false}} -> {:failed, target, out, :new}
        crash -> {:failed, target, Exception.format_exit(crash), :new}
      end

    Process.put({__MODULE__, root}, state)
    state
  end

  defp start(root, target, opts) do
    {pid, ref} = spawn_monitor(fn -> exit({:next, prepare(root, target, opts)}) end)
    Process.put({__MODULE__, root}, {:running, target, pid, ref})
    :preparing
  end

  defp stop({:running, _target, pid, ref}) do
    Process.exit(pid, :kill)

    receive do
      {:DOWN, ^ref, :process, _, _} -> :ok
    end
  end

  # A preparation goes on for a target it brings nearer: starting anew at every
  # landing would never end one.
  defp keep?(root, at, target),
    do: at == target or Git.ancestor?(root, target, at) or on_the_way?(root, at, target)

  defp on_the_way?(root, at, target),
    do: Git.ancestor?(root, at, target) and lock_at(root, at) == lock_at(root, target)

  # The build in the next tree serves `target`, or a commit on the way to it that
  # is past the running build's and on the checkout's own line.
  defp ready(root, target) do
    dir = dir(root)
    commit = built(dir)
    here = built(root) || "HEAD"

    if commit != nil and not refetch?(dir) and
         (commit == target or
            (commit != here and Git.ancestor?(root, here, commit) and
               on_the_way?(root, commit, target) and
               (Git.ancestor?(root, "HEAD", commit) or Git.ancestor?(root, commit, "HEAD")))),
       do: commit
  end

  defp lock_at(root, commit) do
    case Git.run(root, ["rev-parse", "--verify", "-q", commit <> ":mix.lock"]) do
      {:ok, blob} -> blob
      _ -> nil
    end
  end

  defp prepare(root, target, opts) do
    dir = dir(root)
    lib = opts[:elixir_lib] || to_string(:code.lib_dir(:elixir))
    get = opts[:deps_get] || (&Pin.deps_get(&1, lib))

    with :ok <- checked_out(root, dir, target),
         :ok <- seeded(root, dir),
         :ok <- fetch(dir, get),
         :ok <- Runtime.prepare(root, dir, opts[:runtime] || []),
         :ok <- ProductBuild.compiled(dir, opts) do
      relocate(Path.join(dir, "_build"), [dir], root)
      stamp(dir)
    end
  end

  defp checked_out(root, dir, target) do
    File.rm(Path.join(dir, @built))

    case Warm.scratch(root, dir, target) do
      :ok -> :ok
      {:error, {_, out}} -> {:error, "git checkout of #{target} in #{dir}: #{out}"}
    end
  end

  defp seeded(root, dir) do
    copied =
      for name <- ["deps", "_build"],
          from = Path.join(root, name),
          to = Path.join(dir, name),
          File.dir?(from) and not File.dir?(to),
          {out, status} = Gatehouse.Clone.copy(from, to),
          status != 0,
          _ = File.rm_rf(to),
          do: out

    File.rm(Path.join(dir, @built))
    relocate(Path.join(dir, "_build"), [dir, root], dir)
    if copied == [], do: :ok, else: {:error, Enum.join(copied, "\n")}
  end

  defp fetch(dir, get) do
    if read(dir, @lock) == sha(dir) do
      :ok
    else
      fetched(dir, false)
      with :ok <- get.(dir), do: fetched(dir)
    end
  end

  @doc """
  Rewrites the absolute paths under `roots` in the manifests and links of the
  build root `build` to their twins under `to`, so Mix finds the build made
  where it is used.
  """
  @spec relocate(Path.t(), [Path.t()], Path.t()) :: :ok
  def relocate(build, roots, to) do
    for libs <- Path.wildcard(Path.join(build, "*/lib")) do
      Warm.relink(libs, roots, to)
      for lib <- Path.wildcard(Path.join(libs, "*")), do: Warm.relocate(lib, roots, to)
    end

    :ok
  end

  @doc """
  Exchanges `deps/` and `_build/` of `root` and its next build by rename; a
  second call puts them back. The files the move of the checkout wrote get the
  times of the tree the build was made in, so Mix does not take a newer
  `mix.exs` for a changed one.
  """
  @spec swap(Path.t()) :: :ok
  def swap(root) do
    dir = dir(root)
    was = built(root)
    for name <- ["deps", "_build"], do: exchange(Path.join(root, name), Path.join(dir, name))

    for {:ok, files} <- [was && Git.run(root, ["diff", "--name-only", was, "HEAD"])],
        file <- String.split(files, "\n", trim: true),
        {:ok, %File.Stat{mtime: at}} <- [File.stat(Path.join(dir, file), time: :posix)],
        do: File.touch(Path.join(root, file), at)

    :ok
  end

  defp exchange(a, b) do
    out = b <> ".out"
    File.rm_rf!(out)
    if File.exists?(a), do: File.rename!(a, out)
    if File.exists?(b), do: File.rename!(b, a)
    if File.exists?(out), do: File.rename!(out, b)
  end

  @doc "The worktree `root`'s next build is made in."
  @spec dir(Path.t()) :: Path.t()
  def dir(root),
    do: Git.run!(root, ["rev-parse", "--path-format=absolute", "--git-path", "next"])

  @doc "The key of the item that names why `root`'s next build failed."
  @spec key(Path.t()) :: String.t()
  def key(root), do: "deps:" <> Path.basename(root)

  defp sha(root) do
    case File.read(Path.join(root, "mix.lock")) do
      {:ok, text} -> :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)
      _ -> nil
    end
  end

  defp read(root, stamp) do
    case File.read(Path.join(root, stamp)) do
      {:ok, text} -> String.trim(text)
      _ -> nil
    end
  end

  defp write(root, stamp, text) do
    file = Path.join(root, stamp)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, text <> "\n")
  end
end
