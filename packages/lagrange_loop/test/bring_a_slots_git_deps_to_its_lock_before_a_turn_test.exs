# protects: coding-loop/FR-12490 a slot's hex deps meet its mix.lock too, before a turn and before the check behind a turn that moved the lock; coding-loop/FR-2241 and coding-loop/FR-10150 (again after an answer merges the base) a slot's git deps are brought to its mix.lock before a turn, from a local source first, else by the runner's refetch, else the run holds with no ask and the orchestrator is alerted at the third hold (coding-loop/FR-10018), what it writes shared with the pool group (coding-loop/FR-10196); coding-loop/FR-10191 each build root's link into a gone deps cache is repointed at the slot's deps/ before a turn
defmodule BringASlotsGitDepsToItsLockBeforeATurnTest do
  @moduledoc """
  On host 178 on 2026-12-08 slot 3 took a branch whose `mix.lock` pinned
  lagrange 755c9d4 while its `deps/lagrange` stayed at f1d9fe9; every mix
  task of the turn failed with "lock mismatch" and the coder asked a person.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, SlotDeps}
  alias Lagrange.Loop.Store.{Event, Loop}

  @tag scenario: "coding-loop/FR-2241/S1"
  test "the action follows the lock ref, the deps ref and a local source" do
    for {locked, held, source, action} <- [
          {"a", "a", "/src", :keep},
          {"a", "a", nil, :keep},
          {"a", "b", "/src", {:local, "/src"}},
          {"a", "b", nil, :fetch},
          {"a", nil, "/src", {:local, "/src"}},
          {"a", nil, nil, :fetch}
        ] do
      assert SlotDeps.action(locked, held, source) == action, inspect({locked, held, source})
    end
  end

  @tag scenario: "coding-loop/FR-2241/S1"
  test "a stale dependency is taken from the root's deps and recorded, with no refetch", %{
    dir: dir
  } do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, new)
    clone!(upstream, Path.join([root, "deps", "dep"]), new)
    test = self()

    {{:ok, _, loop}, script} =
      run_loop(root, ["c"], [stale_turn(upstream, old, "a"), %{write: %{"lib/b.ex" => "b"}}],
        refetch: fn d -> send(test, {:refetch, d}) end
      )

    assert length(ScriptedAgent.requests(script)) == 2
    refute_received {:refetch, _}

    [event] = events(loop, "slot_deps_synced")
    wt = event.data["dir"]
    assert head(Path.join([wt, "deps", "dep"])) == new

    assert [%{"name" => "dep", "from" => ^old, "to" => ^new, "via" => via}] =
             event.data["deps"]

    assert via == Path.join([root, "deps", "dep"])
  end

  @tag scenario: "coding-loop/FR-2241/S2"
  test "a dependency no local source holds goes to the refetch", %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    slot = Path.join(dir, "slot")
    File.mkdir_p!(slot)
    File.write!(Path.join(slot, "mix.lock"), lock(new))
    checkout = Path.join([slot, "deps", "dep"])
    clone!(upstream, checkout, old)
    sh!(checkout, ["remote", "set-url", "origin", "https://example.invalid/dep.git"])
    other = Path.join([dir, "other", "deps", "dep"])
    sh!(other, ["init", "-q", "-b", "main"], false)
    sh!(other, ["fetch", "-q", upstream, old])

    fetch = fn d ->
      sh!(Path.join([d, "deps", "dep"]), ["fetch", "-q", upstream, new])
      sh!(Path.join([d, "deps", "dep"]), ["checkout", "-q", "--detach", new])
      :ok
    end

    assert {:ok, [%{"name" => "dep", "via" => "deps.get", "to" => ^new}]} =
             SlotDeps.sync(slot, sources: [Path.join(dir, "other")], fetch: fetch)

    assert head(checkout) == new
    assert {:ok, []} = SlotDeps.sync(slot, fetch: fn _ -> flunk("fetched a synced slot") end)
  end

  # On 178 on 2026-12-31 the slots of Lagrange held 22 and 29 hex packages off the lock (ash
  # 3.39.1 for 3.42.1); `deps_own` failed, `readonly` was skipped and 11 runs were refused.
  @tag scenario: "coding-loop/FR-12490/S1"
  test "a stale hex package is taken from a local source at the locked version", %{dir: dir} do
    slot = Path.join(dir, "slot")
    hex!(slot, "1.0.0")
    File.write!(Path.join([slot, "deps", "pkg", "gone.ex"]), "old")
    File.write!(Path.join(slot, "mix.lock"), hex_lock("2.0.0"))
    hex!(Path.join(dir, "other"), "1.5.0")
    hex!(Path.join(dir, "root"), "2.0.0")
    sources = [Path.join(dir, "other"), Path.join(dir, "root")]

    assert {:ok, [%{"name" => "pkg", "from" => "1.0.0", "to" => "2.0.0", "via" => via}]} =
             SlotDeps.sync(slot, sources: sources, fetch: fn _ -> flunk("fetched") end)

    assert via == Path.join([dir, "root", "deps", "pkg"])
    assert Gatehouse.DepsOwn.hex_version(Path.join([slot, "deps", "pkg"])) == "2.0.0"
    refute File.exists?(Path.join([slot, "deps", "pkg", "gone.ex"]))
    assert File.exists?(Path.join([slot, "deps", "pkg", ".fetch"]))
    assert File.ls!(Path.join(slot, "deps")) == ["pkg"]
  end

  @tag scenario: "coding-loop/FR-12490/S2"
  test "a hex package no local source holds goes to the refetch", %{dir: dir} do
    slot = Path.join(dir, "slot")
    hex!(slot, "1.0.0")
    File.write!(Path.join(slot, "mix.lock"), hex_lock("2.0.0"))

    assert {:ok, [%{"to" => "2.0.0", "via" => "deps.get"}]} =
             SlotDeps.sync(slot, fetch: fn d -> hex!(d, "2.0.0") end)

    File.write!(Path.join(slot, "mix.lock"), hex_lock("3.0.0"))
    assert {:error, reason} = SlotDeps.sync(slot, fetch: fn _ -> {:error, "offline"} end)
    assert reason =~ "pkg holds 2.0.0, locked 3.0.0"
  end

  @tag scenario: "coding-loop/FR-12490/S3"
  test "a turn that raises the lock is checked with deps at that lock", %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, old)
    clone!(upstream, Path.join([root, "deps", "dep"]), new)
    test = self()

    turn = %{
      run: fn r -> clone!(upstream, Path.join([r.cwd, "deps", "dep"]), old) end,
      write: %{"lib/a.ex" => "a", "mix.lock" => lock(new)}
    }

    run_loop(root, ["c"], [turn, %{write: %{"lib/b.ex" => "b"}}],
      check: fn wt, _, _, _ ->
        send(test, {:checked, head(Path.join([wt, "deps", "dep"]))})
        check(wt)
      end
    )

    # The next turn's own sync would hide a first check that ran at `old`.
    assert_received {:checked, first}
    assert first == new
  end

  # RESHER slots on 178 on 2026-12-19: 33 to 99 build links each into a deps cache whose key had moved.
  @tag scenario: "coding-loop/FR-10191/S1"
  @tag subject: "coding-loop/FR-10191/S1/each-build-root-before-a-turn"
  test "before a turn each build root's link into a gone deps cache reaches the slot's deps/", %{
    dir: dir
  } do
    slot = Path.join(dir, "slot")
    File.mkdir_p!(Path.join(slot, "deps/dep/priv"))
    File.write!(Path.join(slot, "mix.lock"), "%{}\n")

    links =
      for root <- ["_build/test", "_build/dev", "_build/as-dev2/test"] do
        link = Path.join([slot, root, "lib/dep/priv"])
        File.mkdir_p!(Path.dirname(link))
        File.ln_s!(Path.join(dir, "cache/deps-gone/deps/dep/priv"), link)
        link
      end

    assert {:ok, []} = SlotDeps.sync(slot, fetch: fn _ -> flunk("fetched a synced slot") end)
    for link <- links, do: assert(File.read_link!(link) == Path.join(slot, "deps/dep/priv"))
  end

  # On 178 on 2026-12-18 runs 63d6a7cc, 07ed68de and a2b53b4f failed "not owner" on
  # deps/ files the runner had written as gate, which the coder's account could not write.
  @tag scenario: "coding-loop/FR-10196/S1"
  test "what the sync writes into a pooled slot's deps is shared with the pool group", %{
    dir: dir
  } do
    {upstream, old, new} = upstream!(dir)
    pool = Path.join(dir, "slots")
    File.mkdir_p!(pool)
    File.chmod!(pool, 0o2775)
    slot = Path.join(pool, "1")
    File.mkdir_p!(slot)
    File.write!(Path.join(slot, "mix.lock"), lock(new))
    checkout = Path.join([slot, "deps", "dep"])
    clone!(upstream, checkout, old)
    head_file = Path.join(checkout, ".git/HEAD")

    fetch = fn _d ->
      sh!(checkout, ["fetch", "-q", upstream, new])
      sh!(checkout, ["checkout", "-q", "--detach", new])
      File.chmod!(head_file, 0o644)
      :ok
    end

    assert {:ok, [%{"to" => ^new}]} = SlotDeps.sync(slot, fetch: fetch)
    assert Bitwise.band(File.stat!(head_file).mode, 0o060) == 0o060
    assert File.stat!(head_file).gid == File.stat!(pool).gid
  end

  @tag scenario: "coding-loop/FR-2241/S3"
  test "a mismatch the refetch cannot mend holds the run with no ask before its turn",
       %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, new)
    {loop, script} = offline(root, upstream, old)

    assert length(ScriptedAgent.requests(script)) == 1
    assert_received {:refetch, _}

    [run] = Enum.filter(runs(loop), &(&1.task == "1.2"))
    assert {run.state, run.ask} == {:waiting, nil}

    assert [%{data: data}] =
             Enum.filter(events(loop, "verdict"), &(&1.data["task"] == "1.2"))

    assert data["hold"] == "env:slot-deps"
    assert data["blocked_kind"] == "environment"
    assert data["evidence"] =~ "dep holds #{old}, locked #{new}"
    assert data["evidence"] =~ "offline"
    assert Blocked.lifted?(root, "main", "c", data["hold"])
    assert Enum.map(Blocked.held(root), &elem(&1, 0).id) == [run.id]
    assert slot_alerts(root) == []
  end

  @tag scenario: "coding-loop/FR-10018/S2"
  test "the third environment hold of a task alerts the orchestrator", %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, new)

    before =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "1"},
        action: :start
      )
      |> Ash.update!(%{outcome: :failed}, action: :finish)

    for _ <- 1..(Blocked.env_limit() - 1),
        do:
          Ash.create!(
            Event,
            %{
              loop_id: before.id,
              repo_root: root,
              change: "c",
              task: "1.2",
              kind: "verdict",
              data: %{"task" => "1.2", "verdict" => "held", "blocked_kind" => "environment"}
            },
            action: :record
          )

    {loop, _script} = offline(root, upstream, old)

    assert [%{ask: nil, state: :waiting}] = Enum.filter(runs(loop), &(&1.task == "1.2"))
    assert [item] = slot_alerts(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "held #{Blocked.env_limit()} times"
  end

  # On 178 from 2026-12-13 to 15, 46 coder turns found a slot whose deps missed the lock
  # the answer's base merge brought (ash_sdui_daisyui absent, lagrange out of date).
  @tag scenario: "coding-loop/FR-10150/S1"
  test "an answer that merges a base with a new lock brings deps to it before the turn",
       %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, old)
    clone!(upstream, Path.join([root, "deps", "dep"]), new)
    test = self()

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          run: fn r -> clone!(upstream, Path.join([r.cwd, "deps", "dep"]), old) end,
          write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "e"}
        }
      ])

    parked = Enum.find(runs(loop), &(&1.state == :waiting))
    write!(root, "mix.lock", lock(new))
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "raise dep"])

    seen = %{
      run: fn r -> send(test, {:dep, head(Path.join([r.cwd, "deps", "dep"]))}) end,
      write: %{"lib/a.ex" => "done"}
    }

    Elixir.Agent.update(script, &%{&1 | steps: [seen]})

    Lagrange.Loop.Runner.answer(root, String.slice(parked.id, 0, 8), "go on",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end
    )

    assert_received {:dep, ^new}

    assert Enum.any?(
             events(loop, "slot_deps_synced"),
             &match?(%{"deps" => [%{"to" => ^new}]}, &1.data)
           )
  end

  defp offline(root, upstream, old) do
    test = self()

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [stale_turn(upstream, old, "a"), %{write: %{"lib/b.ex" => "b"}}],
        refetch: fn d ->
          send(test, {:refetch, d})
          {:error, "offline"}
        end
      )

    {loop, script}
  end

  defp slot_alerts(root),
    do: Enum.filter(Lagrange.Loop.Inbox.items(root), &(&1.key == "harness:c:1.2:slot-deps"))

  # The first turn leaves `deps/dep` at `old` in the worktree, as a branch
  # switch leaves a slot's deps at the previous branch's lock.
  defp stale_turn(upstream, old, name) do
    %{
      run: fn r -> clone!(upstream, Path.join([r.cwd, "deps", "dep"]), old) end,
      write: %{"lib/#{name}.ex" => name}
    }
  end

  defp upstream!(dir) do
    upstream = Path.join(dir, "dep")
    sh!(upstream, ["init", "-q", "-b", "main"], false)

    sh!(upstream, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "commit",
      "-q",
      "--allow-empty",
      "-m",
      "old"
    ])

    old = head(upstream)

    sh!(upstream, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "commit",
      "-q",
      "--allow-empty",
      "-m",
      "new"
    ])

    {upstream, old, head(upstream)}
  end

  defp product!(dir, new) do
    repo!(
      dir,
      %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`", "1.2 Edit `lib/b.ex`"])}},
      files: %{"mix.lock" => lock(new), ".gitignore" => "/deps/\n"}
    )
  end

  defp lock(rev),
    do: ~s(%{\n  "dep": {:git, "https://example.invalid/dep.git", "#{rev}", []},\n}\n)

  defp hex_lock(version),
    do: ~s(%{\n  "pkg": {:hex, :pkg, "#{version}", "a", [:mix], [], "hexpm", "b"},\n}\n)

  defp hex!(checkout, version) do
    package = Path.join([checkout, "deps", "pkg"])
    File.mkdir_p!(package)

    File.write!(
      Path.join(package, "hex_metadata.config"),
      ~s({<<"version">>,<<"#{version}">>}.\n)
    )
  end

  defp clone!(upstream, path, rev) do
    File.mkdir_p!(Path.dirname(path))
    {_, 0} = System.cmd("git", ["clone", "-q", upstream, path], stderr_to_stdout: true)
    sh!(path, ["checkout", "-q", "--detach", rev])
  end

  defp sh!(path, args, exists \\ true) do
    unless exists, do: File.mkdir_p!(path)
    {out, 0} = System.cmd("git", ["-C", path | args], stderr_to_stdout: true)
    out
  end

  defp head(path), do: String.trim(sh!(path, ["rev-parse", "HEAD"]))
end
