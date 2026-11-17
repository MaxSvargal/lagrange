defmodule Gatehouse.OpenSpec.Warm do
  @moduledoc """
  A worktree's warm build (`testing/FR-1326`, `testing/FR-1327`).

  `check/1` reads a worktree's `_build/*/lib/*/` links and the `priv/` of its
  native dependencies with `lstat` and directory listings only: it starts no
  `mix` and reads no file content. It names each dependency whose build link
  dangles into `deps/`, or whose native code (`c_src`, a `Makefile`, `priv/native`) has
  a `priv/` with no file in it, here or in a build, with the command that mends it.
  """

  @type finding :: %{dep: String.t(), kind: :dangling | :no_shared_object, fix: String.t()}

  @doc "The findings of `dir`'s build, `[]` when it is warm."
  @spec check(Path.t()) :: [finding()]
  def check(dir) do
    dangling = dangling(dir)
    named = MapSet.new(dangling, & &1.dep)
    unbuilt = Enum.reject(unbuilt(dir), &MapSet.member?(named, &1.dep))
    Enum.sort_by(dangling ++ unbuilt, &{&1.dep, &1.kind})
  end

  # Each link under `_build/<env>/lib/<dep>/` whose target is missing.
  defp dangling(dir) do
    for link <- Path.wildcard(Path.join(dir, "_build/*/lib/*/*")),
        match?({:ok, _}, :file.read_link(link)),
        not File.exists?(link),
        into_deps?(link),
        uniq: true,
        do: %{
          dep: link |> Path.dirname() |> Path.basename(),
          kind: :dangling,
          fix: "mix gatehouse.worktree.warm #{dir} --from SIBLING"
        }
  end

  # A link whose target is a dependency's directory, the class a fresh `deps/` leaves dangling. A path
  # dependency's `priv/` that its package never made is Mix's own and is not a finding.
  defp into_deps?(link) do
    {:ok, target} = :file.read_link(link)
    "deps" in Path.split(Path.expand(to_string(target), Path.dirname(link)))
  end

  # Each native dependency (`c_src`, a `Makefile` or `priv/native`) whose `priv/` exists and holds no
  # file at all, here or in a build's `priv/`. A dependency with a port executable in `priv/` is built.
  defp unbuilt(dir) do
    for dep_dir <- Path.wildcard(Path.join(dir, "deps/*")),
        dep = Path.basename(dep_dir),
        native?(dep_dir),
        File.dir?(Path.join(dep_dir, "priv")),
        not built?(dir, dep_dir, dep),
        uniq: true,
        do: %{dep: dep, kind: :no_shared_object, fix: "mix deps.compile #{dep} --force"}
  end

  defp native?(dep_dir) do
    Enum.any?(~w(c_src Makefile priv/native), &File.exists?(Path.join(dep_dir, &1)))
  end

  defp built?(dir, dep_dir, dep) do
    [Path.join(dep_dir, "priv/**/*"), Path.join(dir, "_build/*/lib/#{dep}/priv/**/*")]
    |> Enum.flat_map(&Path.wildcard/1)
    |> Enum.any?(&File.regular?/1)
  end

  @doc "The findings as the lines a refusal prints."
  @spec describe([finding()]) :: [String.t()]
  def describe(findings) do
    for %{dep: dep, kind: kind, fix: fix} <- findings do
      what =
        if kind == :dangling,
          do: "a _build link of #{dep} points at a file that is missing",
          else: "#{dep} has native code and no built shared object in priv/"

      "#{what}; run: #{fix}"
    end
  end
end
