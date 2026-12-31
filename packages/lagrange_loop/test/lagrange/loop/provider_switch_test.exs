defmodule Lagrange.Loop.ProviderSwitchTest do
  # protects: on a provider pool a refused session never moves to another
  # provider: a `:quota` reset within `switch_after` keeps the batch waiting on
  # its provider, a later or unnamed reset ends the batch for a fresh session on
  # the next pick; the pick's run event replays to the same choice; and no
  # harness process of a turn outlives it (coding-loop/FR-185/S4 to S6, design
  # D4 and D6).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, Pick}
  alias Lagrange.Loop.Agent.Cli

  defp request(dir, resume \\ nil),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "opus"],
      resume: resume,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp pool(names),
    do:
      for(
        name <- names,
        do: %{
          name: name,
          dir: "~#{name}/.claude",
          user: name,
          slots: nil,
          env: [],
          login: "",
          provider: name,
          kind: :claude_cli,
          lanes: 1
        }
      )

  defp refused(type, reset) do
    [
      %{"type" => "system", "subtype" => "init", "session_id" => "s1"},
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "resetsAt" => reset,
          "rateLimitType" => type,
          "utilization" => 1.0
        },
        "session_id" => "s1"
      },
      %{"type" => "result", "is_error" => true, "result" => "limit", "session_id" => "s1"}
    ]
  end

  defp turn!(dir, pool, reset_in, opts \\ []) do
    test = self()

    Accounts.turn(
      request(dir, "s1"),
      fn req ->
        send(test, {:ran, req.as, req.resume})

        {:ok,
         %{session_id: "s1", events: refused("seven_day", System.os_time(:second) + reset_in)}}
      end,
      [
        pool: pool,
        machine: nil,
        waiting: fn -> :ok end,
        limit_wait: 60,
        switch_after: 900,
        batch: hd(pool).provider,
        notify: fn msg -> send(test, {:notify, msg}) end
      ] ++ opts
    )
  end

  @tag scenario: "coding-loop/FR-185/S4"
  test "a :quota reset within switch_after waits on the same provider with no other session",
       %{dir: dir} do
    [a, _b] = pool = pool(["s4-claude-a-#{System.unique_integer([:positive])}", "s4-claude-b"])

    assert {:error, {:limited, _text}} = turn!(dir, pool, 600)
    assert_received {:ran, as, "s1"}
    assert as == a.user
    # The session stayed: no turn ran on the other provider.
    refute_received {:ran, _, _}
  end

  @tag scenario: "coding-loop/FR-185/S5"
  test "a :quota reset past switch_after ends the batch on its provider for the next pick",
       %{dir: dir} do
    [a, _codex] = pool = pool(["s5-claude-a-#{System.unique_integer([:positive])}", "s5-codex-a"])

    assert {:error, {:switch, provider, reset}} = turn!(dir, pool, 5 * 3600)
    assert provider == a.provider
    assert DateTime.diff(reset, DateTime.utc_now()) > 4 * 3600
    assert_received {:ran, _, "s1"}
    # The refused session was not resumed on another provider.
    refute_received {:ran, _, _}
  end

  @tag scenario: "coding-loop/FR-185/S5"
  test "a :quota refusal naming no reset moves the batch too", %{dir: dir} do
    pool = pool(["s5n-claude-a-#{System.unique_integer([:positive])}", "s5n-codex-a"])
    test = self()

    result =
      Accounts.turn(
        request(dir, "s1"),
        fn req ->
          send(test, {:ran, req.as, req.resume})
          {:ok, %{session_id: "s1", events: refused("seven_day", nil)}}
        end,
        pool: pool,
        machine: nil,
        waiting: fn -> :ok end,
        limit_wait: 60,
        switch_after: 900,
        notify: fn _ -> :ok end
      )

    assert {:error, {:switch, _provider, nil}} = result
    assert_received {:ran, _, _}
    refute_received {:ran, _, _}
  end

  @tag scenario: "coding-loop/FR-185/S7"
  @tag subject: "coding-loop/FR-185/S7/the-run-event"
  test "the pick's run event names its inputs and choice and replays to the same pick" do
    now = ~U[2026-12-20 12:00:00Z]

    rows = [
      %{name: "claude-a", kind: :claude_cli, busy: 0, lanes: 1, share: 0.4},
      %{name: "claude-b", kind: :claude_cli, busy: 0, lanes: 1, share: 0.1},
      %{name: "codex-a", kind: :codex_cli, held_until: ~U[2026-12-20 18:00:00Z], share: 0.0}
    ]

    opts = [
      placement: [coder: [kinds: [:claude_cli, :codex_cli]]],
      reviewer_apart: false,
      now: now
    ]

    result = Pick.pick(rows, :coder, opts)
    event = Pick.event(rows, :coder, opts, result)

    assert event["choice"] == "claude-b"
    assert event |> JSON.encode!() |> JSON.decode!() |> Pick.replay() == result
  end

  @tag scenario: "coding-loop/FR-185/S6"
  test "a child the harness left running is stopped when its turn ends", %{dir: dir} do
    pid_file = Path.join(dir, "child.pid")
    cli = Path.join(dir, "fake-claude")

    File.write!(cli, """
    #!/bin/sh
    cat > /dev/null
    sleep 300 > /dev/null 2>&1 &
    echo $! > "#{pid_file}"
    echo '{"type":"result","subtype":"success","is_error":false,"result":"ok","session_id":"s6"}'
    """)

    File.chmod!(cli, 0o755)

    assert {:ok, %{session_id: "s6"}} = Cli.turn(request(dir), executable: cli, silent_ms: nil)

    pid = pid_file |> File.read!() |> String.trim()
    assert {_, status} = System.cmd("kill", ["-0", pid], stderr_to_stdout: true)
    assert status != 0, "the harness child #{pid} outlived its turn"
  end
end
