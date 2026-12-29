defmodule Lagrange.Loop.AccountsTest do
  # protects: every loop on a host spreads its turns over one pool of agent
  # CLI accounts: a new or resumed session takes the least busy unheld
  # account, no account caps its turns (one account or two start alike), a
  # held account is skipped, and an account that refuses (limit or sign-in)
  # is held while the turn moves on; an account naming another Unix user runs
  # its turns as that user.
  use Lagrange.Loop.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Accounts, AccountState, HostProfile, Inbox, LimitHold, Preflight}
  alias Lagrange.Loop.Agent.{Cli, Stream}

  defmodule PoolAgent do
    @moduledoc false
    def turn(request, opts) do
      dir = Enum.find_value(request.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)
      send(opts[:test], {:turn_on, dir, request.resume})

      case opts[:refuse][dir] do
        nil ->
          Lagrange.Loop.Stand.ScriptedAgent.turn(request, opts)

        :signin ->
          {:error, Cli.not_signed_in()}

        events ->
          Lagrange.Loop.Stand.ScriptedAgent.turn(request, Keyword.put(opts, :replay, events))
      end
    end
  end

  defp profile!(dir, accounts) do
    path = Path.join(dir, "loop_host.exs")

    File.write!(
      path,
      inspect(root: Path.join(dir, "host_root"), accounts: accounts)
    )

    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp pool!(dir) do
    profile!(dir, [
      [name: "one", dir: Path.join(dir, "one")],
      [name: "two", dir: Path.join(dir, "two")]
    ])
  end

  defp request(dir, resume \\ nil),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "haiku"],
      resume: resume,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  # A `:sleep` that records each wait and does not take it: a turn that
  # should start at once has no `{:slept, _}`.
  defp slept(ms), do: send(self(), {:slept, ms})

  defp opts(profile, extra \\ []) do
    test = self()

    Keyword.merge(
      [
        pool: Accounts.pool(profile),
        machine: {HostProfile.turns_dir(profile), 4},
        waiting: fn -> send(test, :slot_waiting) end,
        limit_wait: 60,
        notify: &send(test, {:notify, &1})
      ],
      extra
    )
  end

  defp config_dir(request),
    do: Enum.find_value(request.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)

  defp now_s, do: System.system_time(:second)

  @tag scenario: "coding-loop/FR-240/S1"
  test "two turns at once go to two accounts and carry no token", %{dir: dir} do
    profile = pool!(dir)
    out = Path.join(dir, "seen")
    File.mkdir_p!(out)

    cli =
      Path.join(dir, "claude")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        cat > /dev/null
        echo "$CLAUDE_CONFIG_DIR ${CLAUDE_CODE_OAUTH_TOKEN:-none}" > "#{out}/$$"
        sleep 1
        echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
        """)
      )

    File.chmod!(cli, 0o755)
    tokened = %{request(dir) | env: [{"CLAUDE_CODE_OAUTH_TOKEN", "loop-fixture-token"}]}

    [a, b] =
      for _ <- 1..2 do
        Task.async(fn ->
          Accounts.turn(tokened, &Cli.turn(&1, executable: cli), opts(profile))
        end)
      end

    assert {:ok, _} = Task.await(a, 30_000)
    assert {:ok, _} = Task.await(b, 30_000)

    seen = out |> File.ls!() |> Enum.map(&File.read!(Path.join(out, &1))) |> Enum.sort()
    assert seen == ["#{dir}/one none\n", "#{dir}/two none\n"]
  end

  @tag scenario: "coding-loop/FR-240/S2"
  test "a held account is passed over and the turn starts at once on the other", %{dir: dir} do
    profile = pool!(dir)
    LimitHold.place(Path.join(dir, "one"), DateTime.from_unix!(now_s() + 3600), "quota", "loop")

    run = fn req ->
      send(self(), {:ran, config_dir(req)})
      {:ok, %{events: []}}
    end

    assert {:ok, _} = Accounts.turn(request(dir), run, opts(profile, sleep: &slept/1))
    assert_received {:ran, ran}
    assert ran == Path.join(dir, "two")
    refute_received {:slept, _}
    refute_received {:notify, {:waiting, _}}
  end

  @tag scenario: "coding-loop/FR-1910/S1"
  test "a resumed session runs at once on another account when the one that made it is held",
       %{dir: dir} do
    profile = pool!(dir)
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")
    File.mkdir_p!(Path.join([two, "projects", "p"]))
    File.write!(Path.join([two, "projects", "p", "sess-1.jsonl"]), "")
    LimitHold.place(two, DateTime.from_unix!(now_s() + 3600), "quota refused on #{two}", "loop")

    run = fn req ->
      send(self(), {:ran, config_dir(req), req.resume})
      {:ok, %{events: []}}
    end

    assert {:ok, _} =
             Accounts.turn(request(dir, "sess-1"), run, opts(profile, sleep: &slept/1))

    assert_received {:ran, ^one, "sess-1"}
    refute_received {:notify, {:waiting, _}}
    refute_received {:slept, _}
  end

  # Starts `n` turns at once under `profile` and the room `reader` gives; each
  # holds its turn until told to finish. Returns the tasks and how many ran.
  defp start_turns(profile, n, reader) do
    test = self()

    tasks =
      for _ <- 1..n do
        Task.async(fn ->
          Accounts.turn(
            request(Path.dirname(profile.root)),
            fn req ->
              send(test, {:running, config_dir(req)})

              receive do
                :finish -> {:ok, %{events: []}}
              end
            end,
            opts(profile,
              machine: {HostProfile.turns_dir(profile), nil},
              notify: fn _ -> :ok end,
              load_reader: reader,
              sleep: fn _ ->
                receive do
                  :tick -> :ok
                end
              end
            )
          )
        end)
      end

    {tasks, running(n)}
  end

  defp running(n) do
    Enum.flat_map(1..n, fn _ ->
      receive do
        {:running, dir} -> [dir]
      after
        1_000 -> []
      end
    end)
  end

  defp finish(tasks) do
    Enum.each(tasks, &send(&1.pid, :finish))
    Enum.each(tasks, &Task.shutdown(&1, 2_000))
  end

  defp sub!(dir, name) do
    sub = Path.join(dir, name)
    File.mkdir_p!(sub)
    sub
  end

  @idle %{load: 1.0, cores: 4, steal: 0.0, swapped: 0}

  @tag scenario: "coding-loop/FR-1923/S1"
  test "one account or two start the same number of turns at the same load", %{dir: dir} do
    capped = Path.join(dir, "capped.exs")
    File.write!(capped, inspect(accounts: [[name: "one", dir: Path.join(dir, "one"), turns: 1]]))

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => capped})
        assert [%{name: "one"}] = profile.accounts
      end)

    assert log =~ "`one` names `turns`"

    one = sub!(dir, "a")
    two = sub!(dir, "b")
    solo = profile!(one, [[name: "one", dir: Path.join(one, "one")]])

    pair =
      profile!(two, [
        [name: "one", dir: Path.join(two, "one")],
        [name: "two", dir: Path.join(two, "two")]
      ])

    {solo_tasks, solo_ran} = start_turns(solo, 5, fn -> @idle end)
    {pair_tasks, pair_ran} = start_turns(pair, 5, fn -> @idle end)

    assert length(solo_ran) == 5
    assert length(pair_ran) == 5
    assert pair_ran |> Enum.uniq() |> length() == 2
    finish(solo_tasks ++ pair_tasks)

    busy = fn -> %{@idle | load: 64.0, swapped: 4} end
    {solo_tasks, solo_ran} = start_turns(solo, 3, busy)
    {pair_tasks, pair_ran} = start_turns(pair, 3, busy)

    assert solo_ran == []
    assert pair_ran == []
    Enum.each(solo_tasks ++ pair_tasks, &Task.shutdown(&1, :brutal_kill))
  end

  @tag scenario: "coding-loop/FR-1923/S2"
  test "a held account is skipped and the start count holds", %{dir: dir} do
    profile = pool!(dir)
    LimitHold.place(Path.join(dir, "one"), DateTime.from_unix!(now_s() + 3600), "quota", "loop")

    {tasks, ran} = start_turns(profile, 4, fn -> @idle end)

    assert ran == List.duplicate(Path.join(dir, "two"), 4)
    assert LimitHold.until(Path.join(dir, "one")) != nil
    finish(tasks)
    assert Lagrange.Loop.TurnSlots.count(HostProfile.turns_dir(profile)) == 0
  end

  @tag scenario: "coding-loop/FR-240/S5"
  test "an account that is not signed in is held, named to the orchestrator and skipped", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    profile = pool!(dir)
    one = Path.join(dir, "one")

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        profile: profile,
        agent: PoolAgent,
        agent_opts: [
          script: ScriptedAgent.start([%{write: %{"lib/a.ex" => "a"}}]),
          test: self(),
          refuse: %{one => :signin}
        ]
      )

    assert_received {:turn_on, ^one, nil}
    two = Path.join(dir, "two")
    assert_received {:turn_on, ^two, nil}
    assert LimitHold.until(one) != nil

    assert Enum.any?(
             Inbox.items(root),
             &(&1.kind == "notice" and &1.addressee == "orchestrator" and &1.reason =~ "one")
           )
  end

  @tag scenario: "coding-loop/FR-240/S6"
  test "with no pool the turn keeps the loop's environment", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    test = self()

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &send(test, {:env, &1.env})}])

    assert_received {:env, env}
    # coding-loop/FR-471 unsets the caller's dir when `config_dir:` names none (SCR-005 of
    # fix-three-product-lane-tooling-defects-found-on-1115): the turn sets no value.
    assert List.keyfind(env, "CLAUDE_CONFIG_DIR", 0) == {"CLAUDE_CONFIG_DIR", false}

    refute List.keymember?(env, "CLAUDE_CODE_OAUTH_TOKEN", 0)
  end

  @tag scenario: "coding-loop/FR-013/S6"
  test "a session refused for quota holds its account and continues on the other", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    profile = pool!(dir)
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")
    reset = now_s() + 3600

    refused = [
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "resetsAt" => reset,
          "rateLimitType" => "seven_day"
        },
        "session_id" => "s1"
      },
      %{"type" => "result", "is_error" => true, "result" => "limit", "session_id" => "s1"}
    ]

    test = self()

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [],
        profile: profile,
        waits: [sleep: &send(test, {:slept, &1})],
        agent: PoolAgent,
        agent_opts: [
          script: ScriptedAgent.start([%{replay: refused}, %{write: %{"lib/a.ex" => "a"}}]),
          test: self(),
          refuse: %{}
        ]
      )

    assert_received {:turn_on, ^one, nil}
    assert_received {:turn_on, ^two, refused_session} when is_binary(refused_session)
    assert DateTime.to_unix(LimitHold.until(one)) == reset
    assert LimitHold.until(two) == nil
    refute_received {:slept, _}
  end

  @billing "Claude Code can't use your Claude subscription, usually because a payment is past due"
  @limit_line "You've hit your 5-hour limit · resets 11:10pm (Europe/Moscow)"

  @call %{
    "type" => "assistant",
    "session_id" => "s1",
    "message" => %{"id" => "m1", "usage" => %{"input_tokens" => 1000, "output_tokens" => 100}}
  }

  defp unmarked(text),
    do: [%{"type" => "result", "is_error" => false, "result" => text, "session_id" => "s1"}]

  @tag scenario: "coding-loop/FR-013/S7"
  test "a billing refusal and a limit line in results not marked errors hold their accounts", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    [one, two, three] = for name <- ~w(one two three), do: Path.join(dir, name)
    profile = profile!(dir, for(d <- [one, two, three], do: [name: Path.basename(d), dir: d]))

    script =
      ScriptedAgent.start([
        %{write: %{"lib/a.ex" => "a"}, replay: [@call | unmarked(@billing)]},
        %{replay: unmarked(@limit_line)},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    {{:ok, outcome, loop}, _} =
      run_loop(root, ["c"], [],
        profile: profile,
        agent: PoolAgent,
        agent_opts: [script: script, test: self(), refuse: %{}]
      )

    assert LimitHold.until(one) != nil
    assert LimitHold.until(two) != nil
    assert LimitHold.until(three) == nil

    for account <- [one, two, three], do: assert_received({:turn_on, ^account, _})
    refute_received {:turn_on, _, _}
    assert outcome == :converged
    assert ScriptedAgent.left(script) == []

    assert ["quota", "rate_limit"] = for(e <- events(loop, "limit_hold"), do: e.data["kind"])

    notices = Enum.filter(Inbox.items(root), &(&1.kind == "notice"))
    assert [_, _] = notices
    assert Enum.all?(notices, &(&1.addressee == "orchestrator"))
    assert [_] = Enum.filter(notices, &(&1.reason =~ "quota refused on #{one};"))
    assert [_] = Enum.filter(notices, &(&1.reason =~ "rate_limit refused on #{two};"))
  end

  @tag scenario: "coding-loop/FR-013/S7"
  test "a result that only talks about limits or billing is no refusal" do
    for text <- [
          "Read `#{@billing}` as a refusal in `stream.ex`.",
          "The runner now holds the account on \"#{@limit_line}\".",
          "5-hour limit reached is now read as a refusal.",
          "Added the usage limit to the billing page; a customer who reached the limit sees it."
        ],
        do: assert(Stream.limit(unmarked(text)) == nil)

    for text <- [@billing, @limit_line, "5-hour limit reached"],
        do: assert(%{source: :text, text: ^text} = Stream.limit(unmarked(text)))
  end

  @tag scenario: "coding-loop/FR-240/S7"
  test "the default sign-in runs with no config dir and no token and holds ~/.claude", %{
    dir: dir
  } do
    profile = profile!(dir, [[name: "own"], [name: "two", dir: Path.join(dir, "two")]])
    out = Path.join(dir, "seen")

    cli =
      Path.join(dir, "claude")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        cat > /dev/null
        echo "${CLAUDE_CONFIG_DIR:-unset} ${CLAUDE_CODE_OAUTH_TOKEN:-none}" > "#{out}"
        echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
        """)
      )

    File.chmod!(cli, 0o755)

    env = [{"CLAUDE_CONFIG_DIR", "/elsewhere"}, {"CLAUDE_CODE_OAUTH_TOKEN", "loop-fixture-token"}]

    assert {:ok, _} =
             Accounts.turn(
               %{request(dir) | env: env},
               &Cli.turn(&1, executable: cli),
               opts(profile)
             )

    assert File.read!(out) == "unset none\n"

    reset = now_s() + 3600

    refused = [
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "resetsAt" => reset,
          "rateLimitType" => "seven_day"
        },
        "session_id" => "s1"
      },
      %{"type" => "result", "is_error" => true, "result" => "limit", "session_id" => "s1"}
    ]

    run = fn req ->
      if config_dir(req) == nil,
        do: {:ok, %{events: refused}},
        else: {:ok, %{events: []}}
    end

    assert {:ok, _} = Accounts.turn(request(dir), run, opts(profile))
    home = Path.join(System.user_home!(), ".claude")
    assert DateTime.to_unix(LimitHold.until(home)) == reset
  end

  @tag scenario: "coding-loop/FR-240/S8"
  test "with no account signed in a turn ends at once with one notice", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    profile = pool!(dir)
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")

    {{:ok, :failed, _loop}, _} =
      run_loop(root, ["c"], [],
        profile: profile,
        agent: PoolAgent,
        agent_opts: [
          script: ScriptedAgent.start([]),
          test: self(),
          refuse: %{one => :signin, two => :signin}
        ]
      )

    assert_received {:turn_on, ^one, nil}
    assert_received {:turn_on, ^two, nil}

    notices =
      Enum.filter(Inbox.items(root), &(&1.kind == "notice" and &1.addressee == "orchestrator"))

    assert [notice] = notices
    assert notice.reason =~ "one"
    assert notice.reason =~ "two"
    assert notice.reason =~ "CLAUDE_CONFIG_DIR=#{one} claude /login"
    refute notice.reason =~ "move"

    run = fn _ ->
      send(self(), :ran)
      {:ok, %{events: []}}
    end

    assert {:error, text} = Accounts.turn(request(dir), run, opts(profile, sleep: &slept/1))
    assert text =~ "not signed in"
    refute_received :ran
    refute_received {:slept, _}
  end

  @tag scenario: "coding-loop/FR-240/S9"
  test "a slot a live turn takes while another turn finds the old one free is kept", %{dir: dir} do
    slots = Path.join(dir, "slots")
    slot = Path.join(slots, "slot-0")
    File.mkdir_p!(slots)
    File.write!(slot, "999999 <0.1.0>")
    live = "#{System.pid()} #{:erlang.pid_to_list(self())}"
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "kill"), """
    #!/bin/sh
    if [ ! -e '#{dir}/raced' ]; then
      touch '#{dir}/raced'
      rm -f '#{slot}'
      printf '%s' '#{live}' > '#{slot}'
    fi
    exit 1
    """)

    File.chmod!(Path.join(bin, "kill"), 0o755)
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH")})

    assert Lagrange.Loop.TurnSlots.count(slots) == 1
    assert File.exists?(Path.join(dir, "raced"))
    assert File.read!(slot) == live
    assert Path.wildcard(Path.join(slots, "*")) == [slot]
  end

  @tag scenario: "coding-loop/FR-240/S9"
  test "empty slot and choice files left by a crash are free, and an old choice file is taken over",
       %{dir: dir} do
    profile = profile!(dir, [[name: "one", dir: Path.join(dir, "one")]])
    root = Path.join(dir, "host_root")
    two_ago = now_s() - 2

    for path <- [
          Path.join([root, "turns", "slot-0"]),
          Path.join([root, "accounts", "one", "slot-0"]),
          Path.join([root, "accounts", ".pick", "slot-0"])
        ] do
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "")
      File.touch!(path, two_ago)
    end

    run = fn _ -> {:ok, %{events: []}} end
    machine = {HostProfile.turns_dir(profile), 1}

    assert {:ok, _} =
             Task.await(
               Task.async(fn ->
                 Accounts.turn(request(dir), run, opts(profile, machine: machine))
               end),
               5_000
             )

    pick = Path.join([root, "accounts", ".pick", "slot-0"])
    File.write!(pick, "#{System.pid()} #{:erlang.pid_to_list(self())}")
    File.touch!(pick, now_s() - 11)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, _} =
                 Task.await(
                   Task.async(fn -> Accounts.turn(request(dir), run, opts(profile)) end),
                   5_000
                 )
      end)

    assert log =~ pick
  end

  @tag scenario: "coding-loop/FR-240/S10"
  test "a turn on the default sign-in of another user runs as that user", %{dir: dir} do
    {request, run, profile, own, seen} = user_pool!(dir)
    LimitHold.place(own, DateTime.add(DateTime.utc_now(), 3600, :second), "quota refused", "loop")

    assert {:ok, %{session_id: "s1"}} = Accounts.turn(request, run, opts(profile))

    assert [as, new] = seen |> File.read!() |> String.split("\n", trim: true)
    assert as == "sudo -n /usr/local/bin/lagrange-as dev2"

    assert new =~
             ~r/^#{Regex.escape(request.cwd)} 0?002 unset agent safe\.directory=\* the-prompt -p /

    assert new =~ "--session-id"
  end

  @tag scenario: "coding-loop/FR-1910/S2"
  test "a session another user's account started resumes on the loop user's own account",
       %{dir: dir} do
    {request, run, profile, own, seen} = user_pool!(dir)
    LimitHold.place(own, DateTime.add(DateTime.utc_now(), 1, :second), "quota refused", "loop")

    assert {:ok, %{session_id: "s1"}} = Accounts.turn(request, run, opts(profile))
    Process.sleep(1_100)
    assert LimitHold.until(own) == nil
    assert {:ok, _} = Accounts.turn(%{request | resume: "s1"}, run, opts(profile))

    assert [as, new, resumed] = seen |> File.read!() |> String.split("\n", trim: true)
    assert as == "sudo -n /usr/local/bin/lagrange-as dev2"
    assert new =~ "--session-id"
    assert resumed =~ ~r/^#{Regex.escape(request.cwd)} \d+ unset agent =/
    assert resumed =~ "--resume s1"
  end

  @tag scenario: "coding-loop/FR-1911/S2"
  test "only a turn whose cwd lies under the profile root is given the session store",
       %{dir: dir} do
    profile = pool!(dir)
    root = Path.join(dir, "host_root")

    run = fn req ->
      send(self(), {:store, Map.get(req, :sessions)})
      {:ok, %{events: []}}
    end

    assert {:ok, _} =
             Accounts.turn(request(Path.join(root, "slots/r-1/1")), run, opts(profile))

    assert_received {:store, store}
    assert store == Path.join(root, "sessions")

    assert {:ok, _} = Accounts.turn(request(Path.join(dir, "elsewhere")), run, opts(profile))
    assert_received {:store, nil}
  end

  defp user_pool!(dir) do
    profile = profile!(dir, [[name: "own"], [name: "dev2", user: "dev2"]])
    own = Path.join(System.user_home!(), ".claude")
    seen = Path.join(dir, "seen")
    work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)

    sudo =
      Path.join(dir, "sudo")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        echo "sudo $1 $2 $3" >> "#{seen}"
        shift 3
        exec "$@"
        """)
      )

    cli =
      Path.join(dir, "claude")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        echo "$(pwd) $(umask) ${CLAUDE_CONFIG_DIR:-unset} $GATEHOUSE_ACTOR $GIT_CONFIG_KEY_0=$GIT_CONFIG_VALUE_0 $(cat) $*" >> "#{seen}"
        echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
        """)
      )

    for exe <- [sudo, cli], do: File.chmod!(exe, 0o755)
    request = %{request(work) | env: [{"CLAUDE_CONFIG_DIR", "/elsewhere"}], prompt: "the-prompt"}
    run = &Cli.turn(&1, executable: cli, sudo: sudo)
    {request, run, profile, own, seen}
  end

  defp rewrite!(dir, accounts),
    do:
      File.write!(
        Path.join(dir, "loop_host.exs"),
        inspect(root: Path.join(dir, "host_root"), accounts: accounts)
      )

  @tag scenario: "coding-loop/FR-1895/S1"
  test "a run's pool follows its profile file when a row moves to a user's sign-in", %{dir: dir} do
    old = Path.join(dir, "old")
    profile = profile!(dir, [[name: "dev2", dir: old]])
    assert [%{dir: ^old, user: nil}] = Accounts.pool(profile)

    rewrite!(dir, [[name: "dev2", user: "dev2"]])
    assert [%{name: "dev2", dir: "~dev2/.claude", user: "dev2"}] = Accounts.pool(profile)

    File.write!(Path.join(dir, "loop_host.exs"), "[accounts: (")
    assert [%{dir: ^old}] = Accounts.pool(profile)
  end

  @tag scenario: "coding-loop/FR-1892/S1"
  test "a hold and a sign-in state on a dir no row names are dropped when the pool loads, logged once",
       %{dir: dir} do
    old = Path.join(dir, "old")
    one = Path.join(dir, "one")
    profile = profile!(dir, [[name: "dev2", dir: old], [name: "one", dir: one]])
    until = DateTime.add(DateTime.utc_now(), 3600, :second)
    LimitHold.place(old, until, LimitHold.signed_out(old), "loop")
    LimitHold.place(one, until, "quota refused on #{one}", "loop")
    AccountState.record(%{name: "dev2", dir: old}, {:no_sign_in, "never signed in"})

    rewrite!(dir, [[name: "dev2", user: "dev2"], [name: "one", dir: one]])
    run = fn _ -> {:ok, %{events: []}} end

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, _} = Accounts.turn(request(dir), run, opts(profile))
      end)

    assert LimitHold.until(old) == nil
    assert AccountState.unsigned() == []
    assert LimitHold.until(one) != nil
    assert length(String.split(log, "lifted the hold")) == 2
    assert length(String.split(log, "dropped the kept sign-in state of #{old}")) == 2

    again =
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, _} = Accounts.turn(request(dir), run, opts(profile))
      end)

    refute again =~ old

    LimitHold.place(old, until, LimitHold.signed_out(old), "loop")
    assert Accounts.forget_unnamed(Accounts.pool(nil, config_dir: one)) == []
    assert LimitHold.until(old) != nil
  end

  @tag scenario: "coding-loop/FR-1893/S1"
  test "a user account's sign-in check runs as that user and reads only the exit status",
       %{dir: dir} do
    seen = Path.join(dir, "seen")
    code = Path.join(dir, "code")

    sudo =
      Path.join(dir, "sudo")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        echo "$*" >> "#{seen}"
        [ -e "#{dir}/refuse" ] && { echo "sudo: a password is required" >&2; exit 1; }
        shift 3
        exec "$@"
        """)
      )

    cli =
      Path.join(dir, "claude")
      |> tap(
        &File.write!(&1, """
        #!/bin/sh
        echo '{"loggedIn": true}'
        exit $(cat "#{code}")
        """)
      )

    for exe <- [sudo, cli], do: File.chmod!(exe, 0o755)
    pool = Accounts.pool(profile!(dir, [[name: "dev2", user: "dev2"]]))
    check = [executable: cli, sudo: sudo, egress: false]

    answers =
      for status <- ["0", "1", "2"] do
        File.write!(code, status)
        [%{status: answer}] = Preflight.sign_ins(Cli, check, pool)
        answer
      end

    assert answers == [:ok, {:error, Cli.not_signed_in()}, :unknown]
    line = File.read!(seen)
    assert line =~ ~r|^-n /usr/local/bin/lagrange-as dev2 sh -c |
    assert line =~ "env -u CLAUDE_CONFIG_DIR -u CLAUDE_CODE_OAUTH_TOKEN"
    assert line =~ "#{cli} auth status --json"

    File.write!(Path.join(dir, "refuse"), "")
    File.write!(code, "0")
    assert Cli.auth_status(Keyword.put(check, :as, "dev2")) == :unknown
  end

  @tag scenario: "coding-loop/FR-1894/S1"
  test "a user account whose turn fails for another reason is not recorded as signed out",
       %{dir: dir} do
    [account] = pool = Accounts.pool(profile!(dir, [[name: "dev2", user: "dev2"]]))
    failed = {:error, {:agent_exit, 1, "sudo: a password is required"}}

    assert Accounts.turn(request(dir), fn _ -> failed end, opts(profile_of(dir), pool: pool)) ==
             failed

    assert LimitHold.until(account.dir) == nil
    assert AccountState.unsigned() == []

    refute Accounts.signed_out_answer?(account, {:error, Cli.missing("claude")})
    refute Accounts.signed_out_answer?(account, :unknown)
    assert Accounts.signed_out_answer?(account, {:error, Cli.not_signed_in()})
    assert Accounts.signed_out_answer?(%{account | user: nil}, {:error, Cli.missing("claude")})

    signed_out = fn _ -> {:error, Cli.not_signed_in()} end
    Accounts.turn(request(dir), signed_out, opts(profile_of(dir), pool: pool))
    assert LimitHold.signed_out?(account.dir)
  end

  defp profile_of(dir) do
    {:ok, profile} =
      HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => Path.join(dir, "loop_host.exs")})

    profile
  end
end
