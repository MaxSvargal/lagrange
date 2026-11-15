# protects: coding-loop/FR-448 a slot whose lock key has a whole seed fetches its dependencies offline first, and falls back to the network once on a miss, which its event records
defmodule Lagrange.Loop.OfflineFetchTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Warm, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)

  setup %{dir: dir} do
    root = repo!(dir, %{}, files: %{"mix.lock" => @lock, ".gitignore" => "/deps/\n/_build/\n"})
    warm = Path.join(dir, "warm")
    src = Path.join(dir, "src")
    write!(src, "deps/dep_a/lib/a.ex", "a")
    write!(src, "_build/test/lib/dep_a/ebin/a.beam", "beam")
    key = Warm.key(@lock, [])
    :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: warm}
    {:ok, root: root, pool: pool}
  end

  # `deps.get` that needs the network fails unless offline, as a host with no
  # route out would; `offline_ok` says whether the cache holds every package.
  defp stub(test, offline_ok) do
    fn ["mix" | args], _dir, env ->
      offline = {"HEX_OFFLINE", "1"} in env
      if args == ["deps.get"], do: send(test, {:deps_get, offline})

      cond do
        args != ["deps.get"] -> {"", 0}
        offline and offline_ok -> {"", 0}
        offline -> {"** (Mix) dep_b is not in the offline cache", 1}
        true -> {"fetched over the network", 0}
      end
    end
  end

  defp event(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
  end

  defp take(root, pool, cmd),
    do:
      Worktree.create(root, "unused", "loop/c/1", "main",
        slots: pool,
        owner: Ecto.UUID.generate(),
        cmd: cmd
      )

  @tag scenario: "coding-loop/FR-448/S1"
  test "a hit fetches offline and touches no network", %{root: root, pool: pool} do
    no_network = fn ["mix" | args], dir, env ->
      if args == ["deps.get"] and {"HEX_OFFLINE", "1"} not in env,
        do: flunk("deps.get reached for the network"),
        else: stub(self(), true).(["mix" | args], dir, env)
    end

    assert {:ok, _slot} = take(root, pool, no_network)
    assert_received {:deps_get, true}
    refute_received {:deps_get, _}
    assert [%{data: %{"source" => "seed", "hit" => true, "miss" => false}}] = event(root)
  end

  @tag scenario: "coding-loop/FR-448/S2"
  test "a seed missing a package fetches offline once, then once over the network",
       %{root: root, pool: pool} do
    assert {:ok, _slot} = take(root, pool, stub(self(), false))
    assert_received {:deps_get, true}
    assert_received {:deps_get, false}
    refute_received {:deps_get, _}
    assert [%{data: %{"hit" => false, "miss" => true, "status" => "ok"}}] = event(root)
  end

  test "with no seed for the key the fetch goes to the network as before", %{root: root, dir: dir} do
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "empty")}
    assert {:ok, _slot} = take(root, pool, stub(self(), true))
    assert_received {:deps_get, false}
    refute_received {:deps_get, _}
    assert [%{data: %{"source" => "cold", "hit" => false, "miss" => false}}] = event(root)
  end
end
