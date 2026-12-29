defmodule Gatehouse.PackageSurface.StrayGitTest do
  # protects: a `.git` directory git does not take for a repository lists no
  # enclosing tree, so the consumers of a tree extracted beside other trees
  # cost what the tree holds, with the same uses (`gates/FR-1999`).
  use ExUnit.Case, async: true

  alias Gatehouse.{PackageSurface, SourceCache}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @siblings 6000
  @memo_bound 100_000

  @tag scenario: ["gates/FR-1999/S1", "gates/FR-1999/S2"]
  test "a stray .git above the consumers lists only them, with the uses of a clean tree",
       %{tmp_dir: tmp} do
    roots = for name <- ~w(a b), do: Path.join([tmp, "base", name, "lib"])
    [a, b] = roots
    File.mkdir_p!(a)
    File.mkdir_p!(b)
    File.write!(Path.join(a, "a.ex"), "defmodule A do\n  def go, do: B.run(1)\nend\n")
    File.write!(Path.join(b, "b.ex"), "defmodule B do\n  def run(x), do: x\nend\n")

    clean = memo_uses(roots)

    File.mkdir_p!(Path.join(tmp, ".git"))
    noise = Path.join(tmp, "other_tree")
    File.mkdir_p!(noise)

    for i <- 1..@siblings,
        do: File.write!(Path.join(noise, "sibling_#{String.pad_leading("#{i}", 50, "0")}.ex"), "")

    stray = memo_uses(roots)

    assert stray.uses == clean.uses
    assert Map.has_key?(stray.uses.calls, {B, :run, 1})
    assert stray.memo_bytes < @memo_bound
    assert stray.listed == []
  end

  defp memo_uses(roots) do
    SourceCache.memoized(fn memo ->
      uses = PackageSurface.uses(roots)

      %{
        uses: uses,
        listed: :ets.match(memo, {{:listing, :"$1"}, :_}),
        memo_bytes: :ets.info(memo, :memory) * :erlang.system_info(:wordsize)
      }
    end)
  end
end
