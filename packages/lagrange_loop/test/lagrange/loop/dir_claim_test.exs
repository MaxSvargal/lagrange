defmodule Lagrange.Loop.DirClaimTest do
  @moduledoc """
  A top- or second-level directory a change names claims only the files its
  tasks name under it, a deeper one keeps its lock when none are named, and
  a path of `loop: [exclusive_paths:]` keeps its lock whatever narrows the
  claim (`Lagrange.Loop.Locks.claims/2`).
  """
  # guards: a bare `lib/`, `test/` or `docs/` mention no longer holds whole changes apart
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Locks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @shapes "test/fixtures/loop/dir_mentions.exs" |> Code.eval_file() |> elem(0)

  defp repo!(root, loop) do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      "[extensions: [Lagrange.Loop.Config], loop: #{inspect(loop)}]\n"
    )

    for dir <- ~w(lib/resher/catalog test/support docs/screens openspec/changes priv) do
      File.mkdir_p!(Path.join(root, dir))
    end

    root
  end

  defp change(root, name, tasks) do
    dir = Path.join([root, "openspec", "changes", name])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "tasks.md"), "## 1. Work\n\n" <> tasks)
    name
  end

  defp waits(claims) do
    for {a, mine} <- claims,
        {b, theirs} <- claims,
        a < b,
        Locks.conflict(mine, [{b, theirs}]),
        do: {a, b}
  end

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "each recorded shape claims only its named files and the exclusive paths",
       %{tmp_dir: root} do
    repo!(root, [])
    names = for {{tasks, _}, i} <- Enum.with_index(@shapes), do: change(root, "c#{i}", tasks)
    claims = Locks.claims(root, names)

    for {{_, expected}, name} <- Enum.zip(@shapes, names) do
      assert {name, Enum.sort(claims[name])} == {name, Enum.sort(expected)}
    end

    assert waits(claims) == [{"c1", "c5"}, {"c6", "c8"}]
  end

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "two changes editing one unclaimed file both start", %{tmp_dir: root} do
    repo!(root, [])
    a = change(root, "a", "- [ ] 1.1 Wire the importer into `lib/`.\n")
    b = change(root, "b", "- [ ] 1.1 Wire the exporter into `lib/`.\n")

    assert Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}]) == nil
  end

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "a product's exclusive path keeps its lock over a shared glob and a top directory",
       %{tmp_dir: root} do
    repo!(root, exclusive_paths: ["lib/resher/schema.gen.ex"], shared_paths: ["lib/resher/*.ex"])
    File.write!(Path.join(root, "lib/resher/schema.gen.ex"), "x\n")
    a = change(root, "a", "- [ ] 1.1 Regenerate `lib/resher/schema.gen.ex`.\n")
    b = change(root, "b", "- [ ] 1.1 Rework `lib/`.\n")

    assert Locks.claim(root, a) == ["path:lib/resher/schema.gen.ex"]
    assert Locks.claim(root, b) == ["path:lib/resher/schema.gen.ex"]
  end
end
