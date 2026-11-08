defmodule Lagrange.Loop.AccountsTest do
  # protects: every loop on a host spreads its turns over one pool of agent
  # CLI accounts: a new session takes the least busy unheld account, a
  # resumed one stays on the account holding it, an account at its turns
  # or held makes a turn wait without a machine slot, and an account that
  # refuses (limit or sign-in) is held while the turn moves on.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Accounts, HostProfile, Inbox, LimitHold}
  alias Lagrange.Loop.Agent.Cli

  defmodule PoolAgent do
    @moduledoc false
    def turn(request, opts) do
      dir = Enum.find_value(request.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)
      send(opts[:test], {:turn_on, dir, request.resume})

      case opts[:refuse][dir] do
        nil ->
          Lagrange.Loop.Test.ScriptedAgent.turn(request, opts)

        :signin ->
          {:error, Cli.not_signed_in()}

        events ->
          Lagrange.Loop.Test.ScriptedAgent.turn(request, Keyword.put(opts, :replay, events))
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

  defp pool!(dir, turns \\ nil) do
    profile!(dir, [
      [name: "one", dir: Path.join(dir, "one"), turns: turns],
      [name: "two", dir: Path.join(dir, "two"), turns: turns]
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
      on_call: fn _ -> :cont end
    }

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
    System.put_env("CLAUDE_CODE_OAUTH_TOKEN", "loop-fixture-token")
    on_exit(fn -> System.delete_env("CLAUDE_CODE_OAUTH_TOKEN") end)

    [a, b] =
      for _ <- 1..2 do
        Task.async(fn ->
          Accounts.turn(request(dir), &Cli.turn(&1, executable: cli), opts(profile))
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
    started = System.monotonic_time(:millisecond)

    run = fn req ->
      send(self(), {:ran, config_dir(req)})
      {:ok, %{events: []}}
    end

    assert {:ok, _} = Accounts.turn(request(dir), run, opts(profile))
    assert_received {:ran, ran}
    assert ran == Path.join(dir, "two")
    assert System.monotonic_time(:millisecond) - started < 2_000
    refute_received {:notify, {:waiting, _}}
  end

  @tag scenario: "coding-loop/FR-240/S3"
  test "a resumed session waits for its own held account", %{dir: dir} do
    profile = pool!(dir)
    two = Path.join(dir, "two")
    File.mkdir_p!(Path.join([two, "projects", "p"]))
    File.write!(Path.join([two, "projects", "p", "sess-1.jsonl"]), "")
    reset = now_s() + 2
    LimitHold.place(two, DateTime.from_unix!(reset), "quota refused on #{two}", "loop")

    assert Enum.any?(Lagrange.Loop.PriorityHold.lines(dir), &(&1 =~ "limit:#{two}"))

    run = fn req ->
      send(self(), {:ran, config_dir(req), System.system_time(:millisecond)})
      {:ok, %{events: []}}
    end

    assert {:ok, _} = Accounts.turn(request(dir, "sess-1"), run, opts(profile))
    assert_received {:notify, {:waiting, _}}
    assert_received {:ran, ^two, at}
    assert at >= reset * 1000
  end

  @tag scenario: "coding-loop/FR-240/S4"
  test "an account at its turns makes a turn wait without a machine slot", %{dir: dir} do
    profile = profile!(dir, [[name: "one", dir: Path.join(dir, "one"), turns: 1]])
    test = self()

    first =
      Task.async(fn ->
        Accounts.turn(
          request(dir),
          fn _ ->
            send(test, :first_running)

            receive do
              :finish -> {:ok, %{events: []}}
            end
          end,
          opts(profile, notify: fn _ -> :ok end)
        )
      end)

    assert_receive :first_running, 5_000
    waiting = opts(profile)

    second =
      Task.async(fn ->
        Accounts.turn(
          request(dir),
          fn _ ->
            send(test, :second_running)
            {:ok, %{events: []}}
          end,
          waiting
        )
      end)

    assert_receive :slot_waiting, 5_000
    refute_received :second_running
    Process.sleep(300)
    assert Lagrange.Loop.TurnSlots.count(HostProfile.turns_dir(profile)) == 1

    send(first.pid, :finish)
    assert {:ok, _} = Task.await(first)
    assert {:ok, _} = Task.await(second)
    assert_received :second_running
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
    refute List.keymember?(env, "CLAUDE_CONFIG_DIR", 0)
    refute List.keymember?(env, "CLAUDE_CODE_OAUTH_TOKEN", 0)
  end

  @tag scenario: "coding-loop/FR-013/S6"
  test "a new session refused for quota holds its account and starts again on the other", %{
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

    started = System.monotonic_time(:millisecond)

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [],
        profile: profile,
        agent: PoolAgent,
        agent_opts: [
          script: ScriptedAgent.start([%{replay: refused}, %{write: %{"lib/a.ex" => "a"}}]),
          test: self(),
          refuse: %{}
        ]
      )

    assert_received {:turn_on, ^one, nil}
    assert_received {:turn_on, ^two, nil}
    assert DateTime.to_unix(LimitHold.until(one)) == reset
    assert LimitHold.until(two) == nil
    assert System.monotonic_time(:millisecond) - started < 30_000
  end
end
