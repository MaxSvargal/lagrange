defmodule Gatehouse.Githooks do
  @moduledoc """
  The git hooks gatehouse ships, and pointing a checkout's `core.hooksPath`
  at them wherever the dependency resolved to.
  """

  @source Path.expand("../..", __DIR__)

  @doc "The hooks directory of the `gatehouse` the current Mix project resolved."
  def dir do
    package = Mix.Project.deps_paths()[:gatehouse] || Path.dirname(Mix.Project.project_file())
    Path.join(package, "priv/githooks")
  end

  @doc """
  The hooks directory that holds the message hook alone (`verification/FR-1425`):
  its `commit-msg` runs the one in `dir/0`, and no `pre-commit` or `pre-push` exists in it.
  """
  def commit_msg_dir, do: Path.join(dir(), "commit-msg-only")

  @doc """
  Sets `root`'s `core.hooksPath` to `hooks` unless it names an existing
  directory that is not a gatehouse's `priv/githooks`. The path is written relative to the
  checkout's top level when `hooks` lies under it, so each linked worktree
  resolves it to its own.
  """
  @spec install(String.t(), String.t()) :: :ok | {:kept, String.t()} | :no_checkout
  def install(root, hooks \\ dir()) do
    case git(root, ["rev-parse", "--show-prefix"]) do
      {prefix, 0} ->
        case git(root, ["config", "core.hooksPath"]) do
          {current, 0} when current != "" ->
            if gatehouse_hooks?(current) or not File.dir?(Path.expand(current, top(root, prefix))),
              do: set(root, prefix, hooks),
              else: {:kept, current}

          _unset ->
            set(root, prefix, hooks)
        end

      _not_a_checkout ->
        :no_checkout
    end
  end

  @doc false
  @spec check(Path.t()) :: :ok | {:error, String.t()}
  def check(root) do
    with {top, 0} <- git(root, ["rev-parse", "--show-toplevel"]),
         {path, 0} when path != "" <- git(root, ["config", "core.hooksPath"]),
         true <- outside?(path, top) do
      {:error,
       "core.hooksPath is #{path}, which is not a relative path inside the checkout #{top}; " <>
         "its hooks come from elsewhere. Run `git config --unset core.hooksPath`, then " <>
         "`mix gatehouse.githooks`"}
    else
      _inside_or_unset -> :ok
    end
  end

  # ⚠️ `core.hooksPath` is shared by linked worktrees, so an absolute path inside this
  # checkout still runs this checkout's hooks from theirs.
  defp outside?(path, top) do
    Path.type(path) == :absolute or
      not String.starts_with?(Path.expand(path, top) <> "/", top <> "/")
  end

  @doc """
  Registers the `bookkeeping` merge driver in the checkout at `root` and returns
  its command, naming the script of the `gatehouse` the project resolved. It
  registers the drivers of `Gatehouse.MergeDrivers` too (`coding-loop/FR-358`,
  `coding-loop/FR-2690`). A key that already holds its value is not written
  again, so checkouts made side by side do not contend for the config lock.
  """
  @spec merge_driver(Path.t(), Path.t() | nil) :: String.t() | :no_checkout
  def merge_driver(root, package \\ package()) do
    case git(root, ["rev-parse", "--show-toplevel"]) do
      {top, 0} ->
        driver = "elixir #{script(package, top, "bookkeeping")} %O %A %B %P %L"

        bookkeeping = [
          {"merge.bookkeeping.name", "Bookkeeping rows"},
          {"merge.bookkeeping.driver", driver}
        ]

        :ok = Gatehouse.MergeDrivers.set(root, bookkeeping)
        :ok = Gatehouse.MergeDrivers.register(root, script(package, top, "tasks"))
        driver

      _not_a_checkout ->
        :no_checkout
    end
  end

  @doc """
  Registers every merge driver in the clone at `root`, as a landing does after
  each fetch, and checks them: `:ok`, or the names of the drivers a merge there
  would miss, a clone whose config takes no write among them (`coding-loop/FR-1574`).
  """
  @spec merge_drivers(Path.t(), Path.t()) :: :ok | {:error, [String.t()]}
  def merge_drivers(root, package \\ package()) do
    try do
      merge_driver(root, package)
    rescue
      # The check below names what the refused write left missing.
      RuntimeError -> :ok
    end

    {top, 0} = git(root, ["rev-parse", "--show-toplevel"])
    Gatehouse.MergeDrivers.check(root, script(package, top, "tasks"))
  end

  defp script(package, top, name),
    do: Path.relative_to(Path.join(package, "priv/#{name}_merge.exs"), top)

  # Outside a project that depends on gatehouse, its own source.
  defp package, do: (Mix.Project.get() && Mix.Project.deps_paths()[:gatehouse]) || @source

  defp gatehouse_hooks?(path) do
    parts = Path.split(path)

    Enum.take(parts, -3) == ~w(gatehouse priv githooks) or
      Enum.take(parts, -4) == ~w(gatehouse priv githooks commit-msg-only)
  end

  defp top(root, prefix),
    do: Enum.reduce(Path.split(prefix), Path.expand(root), fn _, dir -> Path.dirname(dir) end)

  defp set(root, prefix, hooks) do
    top = top(root, prefix)
    hooks = Path.expand(hooks)
    relative = Path.relative_to(hooks, top)
    path = if relative == hooks, do: hooks, else: relative

    Gatehouse.MergeDrivers.set(root, [{"core.hooksPath", path}])
  end

  defp git(root, args) do
    {out, status} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    {String.trim(out), status}
  end
end
