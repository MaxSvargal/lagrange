defmodule Lagrange.Loop.MachineCheckTest do
  # protects: coding-loop/FR-2061, a cause the runner can read from the slot or the
  # host is a machine park for the orchestrator; with every check green, or one that
  # cannot run, the ask stays as the coder wrote it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Inbox, MachineCheck, Settle}

  @calm %{load: 0.5, cores: 1, proof: false}

  # A turn that stops short with a blocked note of `kind`.
  defp stops(kind, turn \\ %{}) do
    Map.merge(turn, %{
      note: %{
        "partial" => true,
        "done" => "nothing",
        "fragile" => "nothing",
        "not_done" => "the owner must fix this checkout",
        "next" => "wait",
        "decisions" => [],
        "stable_files" => [],
        "follow_ups" => [],
        "blocked" => %{
          "kind" => kind,
          "text" => "the owner must fix this checkout",
          "evidence" => "mix compile: exit 1"
        }
      }
    })
  end

  defp parked(dir, turns, opts \\ []) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    if lock = opts[:lock] do
      write!(root, "mix.lock", lock)
      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "lock"])
    end

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], turns, Keyword.delete(opts, :lock))
    [run] = runs(loop)
    {root, run}
  end

  # The checkout of git dependency `name` in `slot`; its commit.
  defp dep!(slot, name) do
    dep = Path.join([slot, "deps", name])
    File.mkdir_p!(dep)
    git!(dep, ["init", "-q"])
    git!(dep, ~w(-c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one))
    git!(dep, ["rev-parse", "HEAD"])
  end

  defp host(opts \\ []), do: Map.merge(%{per_core: 1.0, reading: fn -> @calm end}, Map.new(opts))

  @tag scenario: "coding-loop/FR-2061/S1"
  test "a slot whose deps are behind its lock parks for the orchestrator", %{dir: dir} do
    locked = String.duplicate("a", 40)
    test = self()
    fetched = %{run: fn request -> send(test, {:held, dep!(request.cwd, "x")}) end}

    {root, run} =
      parked(dir, [stops("missing_machine", fetched)],
        lock: ~s(%{\n  "x": {:git, "https://example.com/x.git", "#{locked}", []},\n}\n)
      )

    assert_received {:held, held}
    assert run.kind == "deps_behind_lock"
    assert run.ask =~ "the owner must fix this checkout"
    assert run.ask =~ held
    assert run.ask =~ locked
    assert Decide.addressee(root, run) == "orchestrator"
    assert [%{kind: "raised", addressee: "orchestrator"}] = Inbox.items(root)

    later = DateTime.add(DateTime.utc_now(), 86_400)
    assert Settle.tick(root, git!(root, ["rev-parse", "HEAD"]), [], now: later) == []
  end

  @tag scenario: "coding-loop/FR-2061/S2"
  test "a slot of another account is a slot_owner fault", %{dir: dir} do
    File.mkdir_p!(Path.join(dir, "_build/test"))

    assert MachineCheck.run(dir, host()) == :ok
    assert {:fail, "slot_owner", evidence} = MachineCheck.run(dir, host(uid: "4242"))
    assert evidence =~ Path.join(dir, "_build")
    assert evidence =~ "4242"
  end

  @tag scenario: "coding-loop/FR-2061/S2"
  test "a directory the pool's group may write is no fault, a file in it is", %{dir: dir} do
    build = Path.join(dir, "_build")
    File.mkdir_p!(Path.join(build, "test"))
    Enum.each([build, Path.join(build, "test")], &File.chmod!(&1, 0o2775))

    assert MachineCheck.run(dir, host(uid: "4242")) == :ok

    prepared = Path.join(build, "gatehouse_prepared")
    File.write!(prepared, "")
    assert {:fail, "slot_owner", evidence} = MachineCheck.run(dir, host(uid: "4242"))
    assert evidence =~ prepared
  end

  @tag scenario: "coding-loop/FR-2061/S2"
  test "a coder's own build root and a link to the shared deps are no fault", %{dir: dir} do
    shared = Path.join(dir, "shared")
    slot = Path.join(dir, "slot")
    Enum.each([shared, slot], &File.mkdir_p!/1)
    File.ln_s!(shared, Path.join(slot, "deps"))

    assert MachineCheck.run(slot, host(uid: "4242")) == :ok
  end

  @tag scenario: "coding-loop/FR-2061/S3"
  test "a person cause with a healthy machine keeps its ask", %{dir: dir} do
    {_root, run} = parked(dir, List.duplicate(stops("needs_person"), 2))

    assert run.kind == "agent"

    assert run.ask ==
             "blocked: task 1.1: the owner must fix this checkout"
  end

  @tag scenario: "coding-loop/FR-2061/S3"
  test "a check that cannot run keeps the ask", %{dir: dir} do
    Gatehouse.Config.put_scoped(:disk_free_bytes, fn -> raise "no df" end)
    {_root, run} = parked(dir, List.duplicate(stops("needs_person"), 2))

    assert run.kind == "agent"
    refute run.ask =~ "the runner's check"
  end

  @tag scenario: "coding-loop/FR-2061/S3"
  test "a decision only a person takes is not read as a machine's", %{dir: dir} do
    Gatehouse.Config.put_scoped(:disk_free_bytes, 0)
    {_root, run} = parked(dir, [stops("data_loss")])

    assert run.kind == "agent"
  end

  @tag scenario: "coding-loop/FR-2061/S1"
  test "a gate stopped at its wall time on a loaded host is a host_load park", %{dir: dir} do
    check = fn d, _gate, _base, _opts ->
      if File.exists?(Path.join(d, "lib/a.ex")),
        do: %{check(d) | passed: false} |> Map.put(:environment, :wall_time),
        else: check(d)
    end

    {_root, run} =
      parked(dir, [%{write: %{"lib/a.ex" => "a"}}],
        check: check,
        load_reader: fn -> %{@calm | load: 40.0} end
      )

    assert run.kind == "host_load"
    assert run.ask =~ "one-minute load is 40.0, over its bound of 2.0"
    assert MachineCheck.run(dir, host(reading: fn -> %{@calm | load: 40.0} end)) == :ok
  end
end
