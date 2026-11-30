defmodule Gatehouse.OpenSpec.LandUrgentTest do
  # protects: coding-loop/FR-1966 - urgent entries form their own batches first
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Train

  @t0 ~U[2026-11-30 10:00:00Z]

  defp entry(name, at, extra \\ %{}) do
    Map.merge(
      %{
        "branch" => "lane/" <> name,
        "head" => "h-" <> name,
        "queued" => @t0 |> DateTime.add(at) |> DateTime.to_iso8601()
      },
      extra
    )
  end

  defp names(entries), do: Enum.map(entries, &String.replace_prefix(&1["branch"], "lane/", ""))

  @urgent %{"priority" => "urgent"}

  @tag scenario: "coding-loop/FR-1966/S1"
  test "urgent entries form a batch of their own ahead of older normal ones" do
    queue = [entry("a", 0), entry("b", 1), entry("u1", 2, @urgent), entry("u2", 3, @urgent)]

    {taken, rest} = Train.pick(queue, Train.settings(max_lanes: 3))

    assert names(taken) == ~w(u1 u2)
    assert names(rest) == ~w(a b)
  end

  @tag scenario: "coding-loop/FR-1966/S2"
  test "an urgent entry is due at once" do
    settings = Train.settings(settle_s: 300)
    now = DateTime.add(@t0, 1)

    assert Train.due?([entry("u", 0, @urgent)], now, settings)
    refute Train.due?([entry("n", 0)], now, settings)
  end

  @tag scenario: "coding-loop/FR-1966/S3"
  test "with no urgent entry the approving entry is picked first" do
    queue = [entry("a", 0), entry("b", 1), entry("c", 2, %{"approve" => ["x"]})]

    {taken, rest} = Train.pick(queue, Train.settings(max_lanes: 2))

    assert names(taken) == ~w(a c)
    assert names(rest) == ~w(b)
  end

  test "an urgent batch is capped by max_lanes and keeps queue order" do
    queue = for {n, i} <- Enum.with_index(~w(u1 u2 u3)), do: entry(n, i, @urgent)

    {taken, rest} = Train.pick([entry("a", -1) | queue], Train.settings(max_lanes: 2))

    assert names(taken) == ~w(u1 u2)
    assert names(rest) == ~w(a u3)
  end

  describe "mix gatehouse.land enqueue --urgent" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    setup %{tmp_dir: dir} do
      main = Path.join(dir, "repo")
      put(main, "README.md", "fixture\n")
      put(main, ".gatehouse.exs", "[land: [hotfix_grants: [\"20\"]]]\n")
      git_init(main)
      commit(main, "init")
      path = Path.join([dir, "wt", "u"])
      git(main, ["worktree", "add", "-q", "-b", "lane/u", path, "main"])
      put(path, "u.txt", "u\n")
      commit(path, "Add u")
      {:ok, main: main}
    end

    defp enqueue(main, flags, opts \\ []),
      do:
        Land.command(main, ["enqueue", "lane/u" | flags], Keyword.put_new(opts, :actor, "person"))

    test "a held grant and a reason queue an urgent entry", %{main: main} do
      assert {0, text} = enqueue(main, ~w(--urgent --grant 20 --reason red-main))
      assert text =~ "urgent by grant 20"

      assert [%{"priority" => "urgent", "grant" => "20", "reason" => "red-main"}] =
               Land.queue(main)
    end

    test "--urgent without a held grant or a reason is refused and queues nothing", %{
      main: main
    } do
      assert {1, text} = enqueue(main, ~w(--urgent --reason x))
      assert text =~ "needs --grant"
      assert {1, text} = enqueue(main, ~w(--urgent --grant 7 --reason x))
      assert text =~ "grant 7 is not held for hotfix"
      assert {1, text} = enqueue(main, ~w(--urgent --grant 20))
      assert text =~ "needs --reason"
      assert Land.queue(main) == []
    end

    test "an agent never queues an urgent entry", %{main: main} do
      assert {1, text} = enqueue(main, ~w(--urgent --grant 20 --reason x), actor: "agent")
      assert text =~ "agent"
      assert Land.queue(main) == []
    end

    test "without --urgent the entry is normal", %{main: main} do
      assert {0, _} = enqueue(main, [])
      assert [entry] = Land.queue(main)
      refute Map.has_key?(entry, "priority")
    end
  end
end
