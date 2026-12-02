defmodule Gatehouse.DepsOwn do
  @moduledoc """
  A checkout's `deps` belongs to it and matches its `mix.lock`
  (`testing/FR-1024`): `deps` is no link to another checkout's, and each
  fetched hex or git dependency holds the version or commit the lock names.
  It reads files only, so it runs before `compile`.
  """
  @moduledoc tier: :internal

  @worktree "mix gatehouse.worktree add PATH BRANCH"

  @doc "Each way the checkout at `root` does not own its `deps`, as text."
  @spec findings(Path.t()) :: [String.t()]
  def findings(root) do
    deps = Path.join(root, "deps")

    case File.read_link(deps) do
      {:ok, target} ->
        [
          "deps is a link to #{Path.expand(target, root)}, shared with another checkout: " <>
            "remove the link and give this checkout its own copy with `#{@worktree}`"
        ]

      {:error, _} ->
        behind_lock(root, deps)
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

  defp hex_version(dir) do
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
