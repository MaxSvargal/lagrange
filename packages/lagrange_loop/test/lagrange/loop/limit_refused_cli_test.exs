defmodule Lagrange.Loop.LimitRefusedCliTest do
  # guards: limit_wait is an hour, so a turn that waited for the hold in place
  # would outlive the test instead of passing it.
  # protects: an agent CLI that refuses a session with its plain usage limit
  # line and exits ends the loop turn at once as refused, parks the run and
  # starts no second session; a probe session tells an accepting CLI from a
  # refusing one.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, LimitHold, Probe, Settle}
  alias Lagrange.Loop.Agent.Cli

  @account "/home/one/.claude"

  setup do
    LagrangeTestKit.Env.with_env(%{"CLAUDE_CONFIG_DIR" => @account})
  end

  # A fake agent CLI: each call appends a line to `calls`, prints `out` and exits `code`.
  defp fake_cli!(dir, out, code) do
    calls = Path.join(dir, "calls")
    said = Path.join(dir, "said")
    path = Path.join(dir, "fake-claude")
    File.write!(said, out <> "\n")

    File.write!(path, """
    #!/bin/sh
    echo call >> "#{calls}"
    cat > /dev/null
    cat "#{said}"
    exit #{code}
    """)

    File.chmod!(path, 0o755)
    {path, calls}
  end

  defp calls(file), do: file |> File.read!() |> String.split("\n", trim: true) |> length()

  @refusal "You've hit your 5-hour limit - resets 9pm (Europe/Moscow)"

  @tag scenario: "coding-loop/FR-013/S1"
  @tag subject: "coding-loop/FR-013/S1/a-cli-limit-line"
  test "a CLI that prints its limit line and exits ends the turn at once as refused",
       %{dir: dir} do
    {cli, calls} = fake_cli!(dir, @refusal, 1)

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[limit_wait: 3600, config_dir: #{inspect(@account)}]"
      )

    started = System.monotonic_time(:millisecond)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [], agent: Cli, agent_opts: [executable: cli])

    assert System.monotonic_time(:millisecond) - started < 600_000
    assert calls(calls) == 1
    assert [run] = runs(loop)
    assert run.state == :waiting
    assert Settle.limited?(run.ask)
    assert [%{data: %{"kind" => "rate_limit"}}] = events(loop, "limit_hold")
    assert [%{data: %{"reason" => reason}}] = events(loop, "limit_refused")
    assert reason =~ "held for a usage limit"
    assert events(loop, "harness_fault") == []
    assert DateTime.diff(LimitHold.until(@account), DateTime.utc_now()) > 3000
  end

  @tag scenario: "coding-loop/FR-013/S8"
  @tag subject: "coding-loop/FR-013/S8/the-probe-of-a-cli"
  test "a probe is accepted from an answering CLI and refused from a limit line, which holds the account",
       %{dir: dir} do
    config = Lagrange.Loop.Config.validate(limit_wait: 3600, config_dir: @account)
    pool = Accounts.pool(nil, config)

    ok =
      ~s({"type":"result","subtype":"success","is_error":false,"result":"ok","session_id":"p1"})

    {answering, _} = fake_cli!(Path.join(dir, "ok") |> tap(&File.mkdir_p!/1), ok, 0)

    assert Probe.accepted?(dir, config, pool: pool, agent_opts: [executable: answering])
    assert LimitHold.until(@account) == nil

    {refusing, calls} = fake_cli!(Path.join(dir, "no") |> tap(&File.mkdir_p!/1), @refusal, 1)
    refute Probe.accepted?(dir, config, pool: pool, agent_opts: [executable: refusing])
    assert LimitHold.until(@account) != nil

    refute Probe.accepted?(dir, config, pool: pool, agent_opts: [executable: answering])
    assert calls(calls) == 1
  end
end
