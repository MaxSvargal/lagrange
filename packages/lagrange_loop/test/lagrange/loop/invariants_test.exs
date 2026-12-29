defmodule Lagrange.Loop.InvariantsTest do
  # protects: coding-loop/FR-1956 an alert no inbox read returned reaches the
  # person channel once, and a stale collector heartbeat is a person alert;
  # coding-loop/FR-1957 a stuck unit is healed twice then escalated, and an
  # expired lease frees its locks; coding-loop/FR-1959 a red main places no
  # hold; coding-loop/FR-10027 a hold of a retired kind lifts itself.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Invariants}

  @repo "/srv/loop/lagrange"

  defp channel do
    me = self()
    fn message -> send(me, {:person, message}) end
  end

  defp alert!(key) do
    Inbox.open(@repo, %{
      kind: "alert",
      addressee: "orchestrator",
      reason: "a cause; act: an act",
      evidence: "a file",
      key: "alert:" <> key,
      data: %{"key" => key}
    })
  end

  describe "coding-loop/FR-1956/S1" do
    @describetag scenario: "coding-loop/FR-1956/S1"

    test "an unread alert reaches the person channel" do
      item = alert!("restarts:dev1:lagrange-loop-resher.service")
      now = DateTime.add(item.inserted_at, 31 * 60)

      assert ["alert:restarts:dev1:lagrange-loop-resher.service"] =
               Invariants.route(@repo, [], now, channel())

      assert_received {:person, message}
      assert message =~ "restarts:dev1:lagrange-loop-resher.service"

      assert Invariants.route(@repo, [], DateTime.add(now, 120), channel()) == []
      refute_received {:person, _}
    end

    test "an alert an inbox read returned after its raise stays with the orchestrator" do
      item = alert!("disk:/srv")
      Invariants.read!(@repo, DateTime.add(item.inserted_at, 60))

      assert Invariants.route(@repo, [], DateTime.add(item.inserted_at, 31 * 60), channel()) ==
               []

      refute_received {:person, _}
    end

    test "a read before the raise does not count" do
      before = DateTime.add(DateTime.utc_now(), -3600)
      Invariants.read!(@repo, before)
      item = alert!("disk:/home")

      assert ["alert:disk:/home"] =
               Invariants.route(@repo, [], DateTime.add(item.inserted_at, 31 * 60), channel())
    end
  end

  describe "coding-loop/FR-1956/S2" do
    @describetag scenario: "coding-loop/FR-1956/S2"

    test "a stale heartbeat is a person alert", %{dir: dir} do
      now = ~U[2026-12-01 12:00:00Z]
      path = Path.join(dir, "heartbeat.txt")
      File.write!(path, "#{DateTime.to_unix(now) - 11 * 60}\n")

      assert [alert] = Invariants.heartbeat(path, "130", now)
      assert alert.person
      assert alert.key == "heartbeat:130"
      assert alert.cause =~ "130" and alert.cause =~ "11 min old"

      File.write!(path, "#{DateTime.to_unix(now) - 9 * 60}\n")
      assert Invariants.heartbeat(path, "130", now) == []
    end
  end

  describe "coding-loop/FR-1957/S1" do
    @describetag scenario: "coding-loop/FR-1957/S1"

    @unit "lagrange-loop-resher.service"
    @error "** (UndefinedFunctionError) module Resher.Extensions.Expr.CustomEq is not available"

    defp units!(dir, n, last) do
      units = Path.join(dir, "units")
      File.mkdir_p!(units)
      File.write!(Path.join(units, "units-dev1.txt"), "#{@unit} #{n} #{last} #{@error}\n")
      units
    end

    defp fakes do
      me = self()

      [
        systemctl: fn verb, scope, unit -> send(me, {:systemctl, verb, scope, unit}) end,
        build: fn scope, unit ->
          send(me, {:build, scope, unit})
          :ok
        end
      ]
    end

    defp check(dir, now, n) do
      units = units!(dir, n, DateTime.to_unix(now) - 30)
      Invariants.findings(@repo, [units: units, now: now] ++ fakes())
    end

    test "a crash loop the failed list cannot see is healed twice, then escalated", %{dir: dir} do
      t0 = ~U[2026-11-29 12:00:00Z]
      assert check(dir, DateTime.add(t0, -15 * 60), 3) == []
      refute_received {:systemctl, _, _, _}

      for {minute, n} <- [{0, 12}, {2, 15}] do
        assert [finding] = check(dir, DateTime.add(t0, minute * 60), n)
        refute finding[:person]
        assert finding.key == "stuck:dev1:#{@unit}"
        assert_received {:systemctl, "stop", "dev1", @unit}
        assert_received {:build, "dev1", @unit}
        assert_received {:systemctl, "start", "dev1", @unit}
      end

      assert [finding] = check(dir, DateTime.add(t0, 4 * 60), 18)
      assert finding.person
      assert finding.cause =~ "CustomEq"
      refute_received {:systemctl, _, _, _}
      refute_received {:build, _, _}
    end

    test "a heal waits for a push to finish", %{dir: dir} do
      me = self()
      {:ok, polls} = Agent.start_link(fn -> 0 end)

      opts = [
        systemctl: fn verb, scope, unit ->
          send(me, {:systemctl, verb, scope, unit, Agent.get(polls, & &1)})
        end,
        build: fn _scope, _unit -> :ok end,
        git_children: fn "dev1", @unit ->
          if Agent.get_and_update(polls, &{&1, &1 + 1}) < 2,
            do: ["git push origin loop/c"],
            else: []
        end,
        sleep: fn ms -> send(me, {:slept, ms}) end
      ]

      check = fn at, n ->
        units = units!(dir, n, DateTime.to_unix(at) - 30)
        Invariants.findings(@repo, [units: units, now: at] ++ opts)
      end

      t0 = ~U[2026-11-29 12:00:00Z]
      assert check.(DateTime.add(t0, -15 * 60), 3) == []

      assert [_] = check.(t0, 12)
      assert_received {:slept, 5000}
      assert_received {:slept, 5000}
      refute_received {:slept, _}
      assert_received {:systemctl, "stop", "dev1", @unit, 3}

      Agent.update(polls, fn _ -> -1_000 end)
      assert [_] = check.(DateTime.add(t0, 2 * 60), 15)
      assert_received {:systemctl, "stop", "dev1", @unit, _}
      for _ <- 1..18, do: assert_received({:slept, 5000})
      refute_received {:slept, _}
    end

    test "a unit whose restarts do not rise and that logs is left alone", %{dir: dir} do
      t0 = ~U[2026-11-29 12:00:00Z]
      assert check(dir, DateTime.add(t0, -15 * 60), 3) == []
      assert check(dir, t0, 4) == []
      refute_received {:systemctl, _, _, _}
    end
  end

  describe "coding-loop/FR-1957/S3" do
    @describetag scenario: "coding-loop/FR-1957/S3"

    # {unit, restarts 15 min ago, restarts now, seconds since its last journal line, stopped?, finding?}
    @table [
      {"lagrange-loop-0652844d.service", 0, 0, 38 * 60, false, false},
      {"lagrange-answer-c140e505.service", 0, 0, 160 * 60, false, false},
      {"lagrange-run-1a2b3c4d.service", 0, 0, 45 * 60, false, false},
      {"lagrange-loop-run-1a2b3c4d.service", 0, 0, 45 * 60, false, false},
      {"lagrange-loop-0652844d.service", 0, 4, 30, false, true},
      {"lagrange-loop-resher.service", 0, 0, 31 * 60, true, true},
      {"lagrange-loop-resher.service", 0, 3, 30, true, true},
      {"lagrange-loop-resher.service", 0, 1, 30, false, false}
    ]

    test "a run's unit is never stopped, a watch's unit still heals", %{dir: dir} do
      me = self()
      now = ~U[2026-12-13 11:16:12Z]
      epoch = DateTime.to_unix(now)

      opts = [
        systemctl: fn verb, scope, unit -> send(me, {:systemctl, verb, scope, unit}) end,
        build: fn _scope, _unit -> :ok end,
        git_children: fn _scope, _unit -> [] end
      ]

      for {{unit, before, after_n, quiet, stopped?, finding?}, i} <- Enum.with_index(@table) do
        units = Path.join(dir, "units-#{i}")
        File.mkdir_p!(units)
        write = &File.write!(Path.join(units, "units-gate.txt"), "#{unit} #{&1} #{&2} \n")

        write.(before, epoch - 15 * 60 - 30)
        Invariants.findings(@repo, [units: units, now: DateTime.add(now, -15 * 60)] ++ opts)
        flush_systemctl()

        write.(after_n, epoch - quiet)
        found = Invariants.findings(@repo, [units: units, now: now] ++ opts)
        label = inspect({unit, before, after_n, quiet})

        assert Enum.any?(found, &(&1.key == "stuck:gate:#{unit}")) == finding?, label
        refute Enum.any?(found, &(&1.key == "stuck:gate:#{unit}" and &1[:person])), label

        if stopped?,
          do: assert_received({:systemctl, "stop", "gate", ^unit}, label),
          else: refute_received({:systemctl, _, _, _}, label)

        flush_systemctl()
      end
    end

    defp flush_systemctl do
      receive do
        {:systemctl, _, _, _} -> flush_systemctl()
      after
        0 -> :ok
      end
    end
  end

  describe "coding-loop/FR-1957/S2" do
    @describetag scenario: "coding-loop/FR-1957/S2"

    alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

    test "a lock held by a run with no progress is released" do
      loop =
        Ash.create!(
          Loop,
          %{repo_root: @repo, changes: ["m"], base: "main", kind: "code", locks: ["migration"]},
          action: :start
        )

      run =
        Ash.create!(
          TaskRun,
          %{loop_id: loop.id, repo_root: @repo, change: "m", task: "1.1", branch: "loop/m"},
          action: :start
        )

      event =
        Ash.create!(
          Event,
          %{loop_id: loop.id, task_run_id: run.id, repo_root: @repo, kind: "turn", data: %{}},
          action: :record
        )

      assert Invariants.leases(@repo, DateTime.add(event.inserted_at, 29 * 60)) == []
      assert [_] = Invariants.leases(@repo, DateTime.add(event.inserted_at, 31 * 60))

      assert Ash.get!(Loop, loop.id).locks == []
      run = Ash.get!(TaskRun, run.id)
      assert run.state == :waiting
      assert run.kind == "harness"

      assert [%{data: data}] =
               Event |> Ash.Query.filter(kind == "lease:expired") |> Ash.read!()

      assert data["locks"] == ["migration"]
      assert data["run"] == run.id
    end

    test "a claim with no progress is released" do
      me = self()
      t0 = DateTime.utc_now()
      first = t0 |> DateTime.add(-20 * 60) |> DateTime.to_iso8601()
      holder = "loop:/srv/loop/lagrange on loophost"

      opts = [
        claims: fn -> %{"m" => holder, "n" => holder, "x" => "lane/x on mac"} end,
        release: fn change, by -> send(me, {:released, change, by}) end
      ]

      loop =
        Ash.create!(
          Loop,
          %{repo_root: @repo, changes: ["m", "n"], base: "main", kind: "code"},
          action: :start
        )

      run =
        Ash.create!(
          TaskRun,
          %{loop_id: loop.id, repo_root: @repo, change: "n", task: "1.1", branch: "loop/n"},
          action: :start
        )

      for change <- ["m", "other"] do
        Ash.create!(Event, %{repo_root: @repo, change: change, kind: "turn", data: %{}},
          action: :record
        )
      end

      state = %{"claims" => %{"m" => first, "n" => first}}

      assert {[finding], state} = Invariants.claims(@repo, DateTime.add(t0, 15 * 60), state, opts)
      assert finding.key == "lease:claim:n"
      assert_received {:released, "n", ^holder}
      refute_received {:released, _, _}
      assert state["claims"] == %{"m" => first}

      run = Ash.get!(TaskRun, run.id)
      assert run.state == :waiting
      assert run.kind == "harness"

      assert [%{data: data}] =
               Event |> Ash.Query.filter(kind == "lease:expired") |> Ash.read!()

      assert data["claim"] == "n"
      assert data["runs"] == [run.id]
    end
  end

  describe "coding-loop/FR-1958" do
    alias Lagrange.Loop.Store.{Event, Hold, Item}

    defp hold!(attrs) do
      Ash.create!(
        Hold,
        Map.merge(%{repo_root: @repo, reason: "a reason", lifts: "resume"}, attrs),
        action: :place
      )
    end

    @tag scenario: "coding-loop/FR-1958/S1"
    test "an environment-caused hold lifts when the environment is well" do
      hold = hold!(%{target: "all", by: "loop", check: "disk_floor"})
      now = DateTime.utc_now()

      assert Invariants.holds(@repo, now, checks: %{"disk_floor" => fn -> false end}) == []
      assert is_nil(Ash.get!(Hold, hold.id).lifted_at)

      assert Invariants.holds(@repo, now, checks: %{"disk_floor" => fn -> true end}) == []
      assert Ash.get!(Hold, hold.id).lifted_by == "check:disk_floor"

      assert [%{data: %{"check" => "disk_floor"}}] =
               Event |> Ash.Query.filter(kind == "lifted") |> Ash.read!()
    end

    @tag scenario: "coding-loop/FR-1958/S2"
    test "a person hold past its deadline asks its owner" do
      now = DateTime.utc_now()

      hold =
        hold!(%{target: "staging", by: "orchestrator", until: DateTime.add(now, -60)})

      assert [_] = Invariants.holds(@repo, now)
      assert [_] = Invariants.holds(@repo, DateTime.add(now, 120))
      assert is_nil(Ash.get!(Hold, hold.id).lifted_at)

      assert [item] =
               Item
               |> Ash.Query.filter(kind == "hold:overdue" and is_nil(closed_at))
               |> Ash.read!()

      assert item.addressee == "orchestrator"
      assert item.reason =~ "staging"
    end

    @tag scenario: "coding-loop/FR-1958/S3"
    test "the park ratio opens a fix item, not a hold", %{dir: dir} do
      root = repo!(dir, %{"next" => planned("status: approved\nstream: parky\n")})

      record = fn kind, data ->
        Ash.create!(
          Event,
          %{repo_root: root, change: "gone", kind: kind, data: Map.put(data, "stream", "parky")},
          action: :record
        )
      end

      for i <- 1..6, do: record.("closed", %{"task" => "1.#{i}", "tokens" => 1000})
      for i <- 1..4, do: record.("verdict", %{"task" => "9.#{i}", "verdict" => "waiting"})

      assert tick(root).start == [["next"]]
      tick(root)

      assert [] =
               Hold
               |> Ash.Query.filter(repo_root == ^root and like(target, "stream:%"))
               |> Ash.read!()

      assert [item] =
               Item
               |> Ash.Query.filter(repo_root == ^root and kind == "fix" and is_nil(closed_at))
               |> Ash.read!()

      assert item.key == "stream:park:parky"
      assert item.reason =~ "parky" and item.reason =~ "0.4" and item.reason =~ "0.3"
      assert item.data["ratio"] == 0.4
    end
  end

  describe "coding-loop/FR-1959" do
    alias Lagrange.Loop.Store.{Hold, Item}

    @tip "b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1"
    @parent "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0"

    defp tip(now, prove),
      do: %{
        repo: "lagrange",
        tip: @tip,
        green: @parent,
        landed_at: DateTime.add(now, -61 * 60),
        owner: "lane-7",
        prove: prove
      }

    @tag scenario: "coding-loop/FR-1959/S1"
    test "an unproven main past its bound is an alert" do
      now = DateTime.utc_now()

      assert [finding] = Invariants.main(@repo, [tip(now, nil)], now)
      assert finding.key == "main:unproven:lagrange"
      assert finding.cause =~ String.slice(@tip, 0, 10)

      older = %{tip: @parent, state: :running, started_at: DateTime.add(now, -5 * 60)}
      assert [_] = Invariants.main(@repo, [tip(now, older)], now)

      running = %{tip: @tip, state: :running, started_at: DateTime.add(now, -5 * 60)}
      assert Invariants.main(@repo, [tip(now, running)], now) == []
      assert Invariants.main(@repo, [%{tip(now, nil) | green: @tip}], now) == []
    end

    @tag scenario: "coding-loop/FR-1959/S2"
    test "a red main places no hold and opens one fix item for the owner" do
      now = DateTime.utc_now()
      red = %{tip: @tip, state: :red, started_at: now, step: "test:lagrange_loop"}

      assert [%{key: "main:red:lagrange"}] = Invariants.main(@repo, [tip(now, red)], now)
      assert [_] = Invariants.main(@repo, [tip(now, red)], now)

      assert Hold |> Ash.Query.for_read(:active) |> Ash.read!() == []

      assert [item] = Item |> Ash.Query.filter(kind == "fix") |> Ash.read!()
      assert item.addressee == "lane-7"
      assert item.reason =~ String.slice(@tip, 0, 10)
      assert item.reason =~ "test:lagrange_loop"
    end

    @tag scenario: "coding-loop/FR-1959/S1"
    test "the health pass reads main's green ref and prove", %{dir: dir} do
      work = Path.join(dir, "work")
      mirror = Path.join(dir, "probe.git")
      File.mkdir_p!(work)
      git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
      git!(work, ["init", "-q", "-b", "main"])
      earlier = DateTime.utc_now() |> DateTime.add(-3 * 3600) |> DateTime.to_iso8601()
      landed = DateTime.utc_now() |> DateTime.add(-2 * 3600) |> DateTime.to_iso8601()

      git!(work, ["commit", "-q", "--allow-empty", "-m", "parent"], [
        {"GIT_COMMITTER_DATE", earlier}
      ])

      parent = git!(work, ["rev-parse", "HEAD"])
      git!(work, ["commit", "-q", "--allow-empty", "-m", "tip"], [{"GIT_COMMITTER_DATE", landed}])
      tip = git!(work, ["rev-parse", "HEAD"])
      git!(mirror, ["fetch", "-q", work, "main:main"])
      git!(mirror, ["update-ref", "refs/heads/green", parent])
      File.write!(Path.join(mirror, "lagrange-green-full"), parent <> "\tpassed\n")

      assert [%{repo: "probe", tip: ^tip, green: ^parent, prove: prove}] =
               Invariants.mains([mirror])

      assert %{tip: ^parent, state: :green} = prove

      pass =
        Lagrange.Loop.HealthPass.run(dir,
          mirrors: [mirror],
          log: Path.join(dir, "no-steward.log"),
          units: nil,
          config: [],
          channel: fn _ -> :ok end
        )

      assert finding = Enum.find(pass.findings, &(&1.key == "main:unproven:probe"))
      assert finding.cause =~ String.slice(tip, 0, 10)
    end
  end

  describe "coding-loop/FR-10027" do
    alias Lagrange.Loop.Store.Hold

    @tag scenario: "coding-loop/FR-10027/S1"
    test "a landing hold nothing places lifts itself; other holds stay" do
      place = fn target ->
        Ash.create!(Hold, %{target: target, reason: "r", by: "lane-7"}, action: :place)
      end

      place.("landing:resher")
      place.("change:c")

      Lagrange.Loop.HoldLift.lift("/nowhere", "main")

      assert [%{target: "change:c"}] = Hold |> Ash.Query.for_read(:active) |> Ash.read!()

      assert [%{lifted_by: "platform"}] =
               Hold |> Ash.Query.filter(target == "landing:resher") |> Ash.read!()
    end
  end

  describe "coding-loop/FR-1960" do
    alias Lagrange.Loop.Sessions
    alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

    @tag scenario: "coding-loop/FR-1960/S1"
    test "free seats with runnable work start it" do
      me = self()
      t0 = ~U[2026-12-01 12:00:00Z]

      pass = fn minute, seats ->
        Invariants.findings(@repo,
          now: DateTime.add(t0, minute * 60),
          runnable: fn -> ["ready-change"] end,
          seats: fn -> seats end,
          slots: fn -> 0 end,
          start: fn change -> send(me, {:start, change}) end
        )
      end

      assert pass.(0, 3) == []
      assert pass.(10, 3) == []
      refute_received {:start, _}

      assert [%{key: "idle:178:" <> _}] = pass.(16, 3)
      assert_received {:start, "ready-change"}
      refute_received {:start, _}

      assert [%{data: data}] = Event |> Ash.Query.filter(kind == "idle:178") |> Ash.read!()
      assert data["change"] == "ready-change"
      assert data["seats"] == 3

      assert pass.(17, 1) == []
      assert pass.(40, 1) == []
      refute_received {:start, _}
    end

    @tag scenario: "coding-loop/FR-1960/S2"
    test "an ask whose run ended is closed" do
      loop =
        Ash.create!(Loop, %{repo_root: @repo, changes: ["m"], base: "main", kind: "code"},
          action: :start
        )

      run =
        Ash.create!(
          TaskRun,
          %{loop_id: loop.id, repo_root: @repo, change: "m", task: "2.1", branch: "loop/m"},
          action: :start
        )

      loop = Ash.update!(loop, %{outcome: :stopped}, action: :finish)

      item =
        Inbox.open(@repo, %{
          kind: "raised",
          addressee: "orchestrator",
          change: "m",
          task: "2.1",
          reason: "which seam owns the retry?",
          key: "raised:m:2.1:1",
          data: %{"run" => run.id}
        })

      assert Invariants.asks(@repo, DateTime.add(loop.finished_at, 59 * 60)) == []
      assert is_nil(Ash.get!(Item, item.id).closed_at)

      assert [%{key: "ask:orphan:" <> _}] =
               Invariants.asks(@repo, DateTime.add(loop.finished_at, 61 * 60))

      closed = Ash.get!(Item, item.id)
      assert closed.closed_at
      assert closed.data["notice"] =~ String.slice(loop.id, 0, 10)
      assert closed.data["notice"] =~ "stopped"

      assert [notice] =
               Item
               |> Ash.Query.filter(kind == "notice" and is_nil(closed_at))
               |> Ash.read!()

      assert notice.reason =~ String.slice(loop.id, 0, 10)
    end

    test "the orphan hour counts from the loop's end, not from the ask" do
      loop =
        Ash.create!(Loop, %{repo_root: @repo, changes: ["m"], base: "main", kind: "code"},
          action: :start
        )

      loop = Ash.update!(loop, %{outcome: :stopped}, action: :finish)
      ask = %{kind: "raised", addressee: "orchestrator", reason: "q", key: "raised:old"}

      @repo
      |> Inbox.open(Map.put(ask, :data, %{"loop" => loop.id}))
      |> Ash.Changeset.for_update(:fold, %{})
      |> Ash.Changeset.force_change_attribute(:inserted_at, DateTime.add(loop.finished_at, -7200))
      |> Ash.update!()

      assert Invariants.asks(@repo, DateTime.add(loop.finished_at, 59 * 60)) == []
    end

    test "an ask older than four hours with a live loop goes to the person" do
      item =
        Inbox.open(@repo, %{
          kind: "raised",
          addressee: "orchestrator",
          change: "m",
          task: "2.2",
          reason: "an old question",
          key: "raised:m:2.2:1"
        })

      assert Invariants.asks(@repo, DateTime.add(item.inserted_at, 3 * 3600)) == []
      assert [_] = Invariants.asks(@repo, DateTime.add(item.inserted_at, 4 * 3600 + 60))
      assert Ash.get!(Item, item.id).addressee == "person"
      assert Invariants.asks(@repo, DateTime.add(item.inserted_at, 5 * 3600)) == []
    end

    @tag scenario: "coding-loop/FR-1960/S3"
    test "a stopped lane session past its bound is an alert", %{dir: dir} do
      written = ~U[2026-11-29 18:00:00Z]
      log = Path.join(dir, "lane-9.log")

      File.write!(log, """
      working on task 3.2
      You've hit your 5-hour limit · resets 11:10pm (Europe/Moscow)
      """)

      :ok =
        Sessions.add(%{
          "id" => "lane-9",
          "kind" => "lane",
          "account" => "acct-b",
          "cwd" => dir,
          "log" => log
        })

      seams = [mtime: fn _ -> written end, offset: fn "Europe/Moscow" -> 10_800 end]

      assert Invariants.sessions(~U[2026-11-29 20:19:00Z], seams) == []

      assert [alert] = Invariants.sessions(~U[2026-11-29 20:21:00Z], seams)
      assert alert.key == "session:stopped:lane-9"
      assert alert.cause =~ "lane-9" and alert.cause =~ "acct-b"

      File.write!(log, "[lagrange-loop] resume 1 of 3 of session lane-9\n", [:append])
      assert Invariants.sessions(~U[2026-11-29 20:21:00Z], seams) == []
    end
  end
end
