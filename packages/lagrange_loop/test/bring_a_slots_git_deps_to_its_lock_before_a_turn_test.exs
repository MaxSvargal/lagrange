# protects: coding-loop/FR-2241 a slot's git deps are brought to its mix.lock before a turn, from a local source first, else by the runner's refetch, else the run parks for the orchestrator
defmodule BringASlotsGitDepsToItsLockBeforeATurnTest do
  @moduledoc """
  On host 178 on 2026-12-08 slot 3 took a branch whose `mix.lock` pinned
  lagrange 755c9d4 while its `deps/lagrange` stayed at f1d9fe9; every mix
  task of the turn failed with "lock mismatch" and the coder asked a person.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.SlotDeps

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

  @tag scenario: "coding-loop/FR-2241/S3"
  test "a mismatch the refetch cannot mend parks the run for the orchestrator before its turn",
       %{dir: dir} do
    {upstream, old, new} = upstream!(dir)
    root = product!(dir, new)
    test = self()

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [stale_turn(upstream, old, "a"), %{write: %{"lib/b.ex" => "b"}}],
        refetch: fn d ->
          send(test, {:refetch, d})
          {:error, "offline"}
        end
      )

    assert length(ScriptedAgent.requests(script)) == 1
    assert_received {:refetch, _}

    [run] = Enum.filter(runs(loop), &(&1.task == "1.2"))
    assert run.state == :waiting
    assert run.kind == "harness"
    assert run.ask =~ "harness:slot-deps"
    assert run.ask =~ "dep holds #{old}, locked #{new}"
    assert run.ask =~ "offline"

    assert [item] =
             Lagrange.Loop.Inbox.items(root)
             |> Enum.filter(&(&1.key == "harness:c:1.2:slot-deps"))

    assert item.addressee == "orchestrator"
  end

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
