defmodule Gatehouse.DepsOwn do
  @moduledoc """
  A checkout's `deps` belongs to it and matches its `mix.lock`
  (`testing/FR-1024`): `deps` is no link to another checkout's, and each
  fetched hex or git dependency holds the version or commit the lock names.
  It reads files only, so it runs before `compile`.
  """
  @moduledoc tier: :internal

  @worktree "mix gatehouse.worktree add PATH BRANCH"

  @doc """
  Each way the checkout at `root` does not own its `deps`, as text. The
  commit gate's shadow worktree (`shadow: true`, by default the
  `GATEHOUSE_COMMIT_SHADOW` knob) may link `deps` to its own checkout's.
  """
  @spec findings(Path.t(), keyword()) :: [String.t()]
  def findings(root, opts \\ []) do
    deps = Path.join(root, "deps")

    shadow? =
      Keyword.get_lazy(opts, :shadow, fn ->
        Gatehouse.Config.env("GATEHOUSE_COMMIT_SHADOW") not in [nil, "", "0"]
      end)

    case File.read_link(deps) do
      {:ok, _} when shadow? ->
        if own_deps?(root, deps), do: behind_lock(root, deps), else: linked(root, deps)

      {:ok, _} ->
        linked(root, deps)

      {:error, _} ->
        behind_lock(root, deps)
    end
  end

  defp linked(root, deps) do
    {:ok, target} = File.read_link(deps)

    [
      "deps is a link to #{Path.expand(target, root)}, shared with another checkout: " <>
        "remove the link and give this checkout its own copy with `#{@worktree}`"
    ]
  end

  defp own_deps?(root, deps), do: main_deps?(root, deps) or worktree_deps?(root, deps)

  defp worktree_deps?(root, deps) do
    with {:ok, link} <- File.read_link(deps),
         target = Path.expand(link, root),
         {:ok, %{type: :directory}} <- File.lstat(target),
         {:ok, owner} <- File.stat(Path.dirname(target)),
         {out, 0} <-
           System.cmd("git", ["worktree", "list", "--porcelain"],
             cd: root,
             stderr_to_stdout: true
           ) do
      out
      |> String.split("\n", trim: true)
      |> Enum.flat_map(fn
        "worktree " <> path -> [path]
        _ -> []
      end)
      |> Enum.any?(fn path ->
        match?(
          {:ok, %{major_device: d, inode: i}} when {d, i} == {owner.major_device, owner.inode},
          File.stat(path)
        )
      end)
    else
      _ -> false
    end
  end

  defp main_deps?(root, deps) do
    with {common, 0} <-
           System.cmd("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"],
             cd: root,
             stderr_to_stdout: true
           ),
         {:ok, link} <- File.stat(deps),
         {:ok, main} <- File.stat(Path.join(Path.dirname(String.trim(common)), "deps")) do
      {link.major_device, link.inode} == {main.major_device, main.inode}
    else
      _ -> false
    end
  end

  @doc "The step's run: fails naming each finding and its fix."
  def main(root) do
    case findings(root) do
      [] ->
        Mix.shell().info("deps_own: deps is this checkout's own and matches mix.lock")
        :ok

      findings ->
        {:error, "deps_own:\n" <> Enum.map_join(findings, "\n", &"  #{&1}")}
    end
  end

  defp behind_lock(root, deps) do
    lock = Path.join(root, "mix.lock")

    entries = if File.regular?(lock), do: Mix.Dep.Lock.read(lock), else: %{}

    for {name, entry} <- Enum.sort(entries),
        locked = locked(entry),
        held = held(entry, Path.join(deps, to_string(name))),
        held != locked,
        do: "#{name}: deps holds #{held}, mix.lock names #{locked}; run `mix deps.get`"
  end

  defp locked({:hex, _package, version, _, _, _, _, _}), do: version
  defp locked({:hex, _package, version, _, _, _, _}), do: version
  defp locked({:git, _url, rev, _opts}), do: rev
  defp locked(_), do: nil

  defp held({:hex, _, _, _, _, _, _, _}, dir), do: hex_version(dir)
  defp held({:hex, _, _, _, _, _, _}, dir), do: hex_version(dir)
  defp held({:git, _, _, _}, dir), do: git_head(dir)

  @doc "The version of the hex package fetched into `dir`, nil where it holds none."
  @spec hex_version(Path.t()) :: String.t() | nil
  def hex_version(dir) do
    with {:ok, terms} <- :file.consult(String.to_charlist(Path.join(dir, "hex_metadata.config"))),
         {_, version} <- List.keyfind(terms, "version", 0) do
      version
    else
      _ -> nil
    end
  end

  defp git_head(dir) do
    case File.read(Path.join([dir, ".git", "HEAD"])) do
      {:ok, "ref: " <> _} -> nil
      {:ok, head} -> String.trim(head)
      {:error, _} -> nil
    end
  end
end
