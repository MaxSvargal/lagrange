defmodule Lagrange.Loop.ProviderLimitsTest do
  # protects: each provider has its own lanes and holds: a `:quota` holds only
  # the provider that met it while the others serve, `limits PROVIDER N` binds
  # new turns and never cuts a running one, and `pause --provider` holds one
  # provider until `resume --provider` (coding-loop/FR-186, design D5).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, LimitHold, Pick, ProviderState}

  defp profile!(dir, providers) do
    path = Path.join(dir, "loop_host.exs")

    File.write!(
      path,
      inspect(root: Path.join(dir, "host_root"), tenant: "shop", lanes: 4, providers: providers)
    )

    {:ok, profile} = HostProfile.load(Path.join(dir, "shop"), %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp claude(name, lanes \\ 1),
    do: [
      name: name,
      kind: :claude_cli,
      account: name,
      lanes: lanes,
      lanes_max: 3,
      grant: ["shop"]
    ]

  defp unique(name), do: "#{name}-#{System.unique_integer([:positive])}"

  defp request(dir),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "opus"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp opts(pool, test),
    do: [
      pool: pool,
      machine: nil,
      waiting: fn -> send(test, {:waiting, self()}) end,
      limit_wait: 60,
      switch_after: 900,
      notify: fn msg -> send(test, {:notify, msg}) end
    ]

  # A turn that tells the test it started and ends when the test says.
  defp held_turn(dir, pool, test, extra \\ []) do
    Task.async(fn ->
      Accounts.turn(
        request(dir),
        fn req ->
          send(test, {:started, req.as, self()})
          receive do: (:go -> {:ok, %{session_id: req.as, events: []}})
        end,
        opts(pool, test) ++ extra
      )
    end)
  end

  defp started do
    assert_receive {:started, as, pid}, 5_000
    {as, pid}
  end

  defp quota(reset) do
    [
      %{"type" => "system", "subtype" => "init", "session_id" => "s1"},
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "resetsAt" => reset,
          "rateLimitType" => "seven_day",
          "utilization" => 1.0
        },
        "session_id" => "s1"
      },
      %{"type" => "result", "is_error" => true, "result" => "limit", "session_id" => "s1"}
    ]
  end

  @tag scenario: "coding-loop/FR-186/S1"
  test "a :quota holds only its provider; turns keep starting on the other", %{dir: dir} do
    a = unique("s1-claude-a")
    b = unique("s1-claude-b")
    pool = Accounts.pool(profile!(dir, [claude(a), claude(b)]))
    test = self()
    reset = System.os_time(:second) + 5 * 3600

    assert {:error, {:switch, ^a, _}} =
             Accounts.turn(
               request(dir),
               fn req ->
                 send(test, {:ran, req.as})
                 {:ok, %{session_id: "s1", events: quota(reset)}}
               end,
               opts(pool, test)
             )

    assert_received {:ran, ^a}
    held = for {:notify, {:held, target, :quota, until, _}} <- messages(), do: {target, until}
    assert [{target, until}] = held
    assert target =~ a
    assert DateTime.to_unix(until) == reset
    assert LimitHold.until("~#{a}/.claude") != nil
    assert LimitHold.until("~#{b}/.claude") == nil

    # The next batch is picked onto the provider still serving.
    assert {:ok, turn} =
             Accounts.turn(
               request(dir),
               fn req -> {:ok, %{session_id: req.as, events: []}} end,
               opts(pool, test)
             )

    assert turn.provider == b
  end

  @tag scenario: "coding-loop/FR-186/S2"
  test "lowered lanes let both running turns complete and bind only new turns", %{dir: dir} do
    a = unique("s2-claude-a")
    profile = profile!(dir, [claude(a, 2)])
    pool = Accounts.pool(profile)
    test = self()

    t1 = held_turn(dir, pool, test)
    {_, p1} = started()
    t2 = held_turn(dir, pool, test)
    {_, p2} = started()

    [p] = profile.providers
    assert ProviderState.set_lanes(profile.root, p, 1, "person") == :ok
    pool = Accounts.pool(profile)
    assert [%{lanes: 1}] = pool

    t3 = held_turn(dir, pool, test)
    assert_receive {:waiting, _}, 5_000

    send(p1, :go)
    assert {:ok, _} = Task.await(t1)
    # One turn is still running on a 1-lane provider: the new turn still waits.
    refute_receive {:started, _, _}, 800

    send(p2, :go)
    assert {:ok, _} = Task.await(t2)
    {_, p3} = started()
    send(p3, :go)
    assert {:ok, %{provider: ^a}} = Task.await(t3)
  end

  @tag scenario: "coding-loop/FR-186/S3"
  test "a provider paused by hand starts no turn, finishes its running one and resumes",
       %{dir: dir} do
    b = unique("s3-claude-b")
    profile = profile!(dir, [claude(b, 2)])
    test = self()

    running = held_turn(dir, Accounts.pool(profile), test)
    {_, pid} = started()

    :ok = ProviderState.pause(profile.root, b, "person", "maintenance")
    pool = Accounts.pool(profile)
    assert [%{paused: "person"}] = pool

    # The waiting turn stops between its polls, never while it holds the pick lock.
    stop = fn _ms -> receive do: (:stop -> exit(:normal)), after: (50 -> :ok) end
    waiting = held_turn(dir, pool, test, sleep: stop)
    assert_receive {:waiting, _}, 5_000
    refute_receive {:started, _, _}, 500

    rows = [%{name: b, kind: :claude_cli, paused: ProviderState.paused(profile.root, b)}]
    assert {:wait, [{^b, reason}]} = Pick.pick(rows, :coder)
    assert Pick.shown(reason) == "paused by person"

    send(pid, :go)
    assert {:ok, _} = Task.await(running)
    send(waiting.pid, :stop)
    Task.shutdown(waiting, 5_000)

    :ok = ProviderState.resume(profile.root, b)
    again = held_turn(dir, Accounts.pool(profile), test)
    {_, pid} = started()
    send(pid, :go)
    assert {:ok, %{provider: ^b}} = Task.await(again)
  end

  test "lanes past lanes_max are refused naming the bound and the host profile", %{dir: dir} do
    a = unique("claude-a")
    profile = profile!(dir, [claude(a, 2)])
    [p] = profile.providers

    assert {:error, reason} = ProviderState.set_lanes(profile.root, p, 4, "orchestrator")
    assert reason =~ "lanes_max 3"
    assert reason =~ "host profile"
    assert ProviderState.lanes(profile.root, p) == 2
  end

  defp messages do
    receive do
      msg -> [msg | messages()]
    after
      0 -> []
    end
  end
end
