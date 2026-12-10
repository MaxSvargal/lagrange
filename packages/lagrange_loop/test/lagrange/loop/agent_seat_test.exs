defmodule Lagrange.Loop.AgentSeatTest do
  # protects: coding-loop/FR-1954 the host's one agent session scheduler: the
  # loops' reserved seats stay theirs whatever a foreign workload asks, a CLI
  # refusal stops every new seat until a probe is accepted and the loops are
  # seated first after it, and the wrapper runs the CLI unchanged.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, AgentSeat, LimitHold, Probe, Prompt}
  alias Lagrange.Loop.Agent.Cli

  @wrapper Path.expand(
             "../../../../lagrange_host/priv/ansible/roles/loop_host/files/lagrange-agent-seat",
             __DIR__
           )

  @refusal "You've hit your 5-hour limit - resets 9pm (Europe/Moscow)"
  @ok ~s({"type":"result","subtype":"success","is_error":false,"result":"ok","session_id":"p1"})

  defp store!(dir, seats, share) do
    seats_dir = Path.join(dir, "seats")
    AgentSeat.configure(seats_dir, seats, share)
    seats_dir
  end

  defp fake_cli!(dir, name, out, code) do
    path = Path.join(dir, name)
    said = path <> ".out"
    File.write!(said, out <> "\n")

    File.write!(path, """
    #!/bin/sh
    cat > /dev/null
    cat "#{said}"
    exit #{code}
    """)

    File.chmod!(path, 0o755)
    path
  end

  defp turn(dir, cli, seats, account) do
    request = %{
      prompt: "x",
      system: "",
      settings: Prompt.settings(),
      cwd: dir,
      model: [model: "sonnet", max_turns: 1],
      resume: nil,
      schema: nil,
      tools: nil,
      env: [],
      on_call: fn _context, _call -> :cont end
    }

    Accounts.turn(request, &Cli.turn(&1, executable: cli),
      pool: Accounts.pool(nil, limit_wait: 3600, config_dir: account),
      machine: nil,
      seats: seats,
      waiting: fn -> :ok end,
      limit_wait: 3600,
      session_resumes: 0,
      notify: fn _ -> :ok end
    )
  end

  @tag scenario: "coding-loop/FR-1954/S1"
  test "a foreign workload waits for the loops' reserved seat while a loop turn takes it",
       %{dir: dir} do
    seats = store!(dir, 4, 0.25)

    held = for _ <- 1..3, do: AgentSeat.take(seats, "stand")
    assert Enum.map(held, &elem(&1, 1)) |> Enum.map(&Path.basename/1) == ~w(seat-1 seat-2 seat-3)

    assert AgentSeat.take(seats, "stand") == :wait
    assert {:ok, loop} = AgentSeat.take(seats, "loop")
    assert Path.basename(loop) == "seat-0"
    assert AgentSeat.take(seats, "loop") == :wait

    assert Enum.frequencies_by(AgentSeat.seated(seats), & &1.workload) == %{
             "loop" => 1,
             "stand" => 3
           }

    AgentSeat.give(loop)
    assert AgentSeat.take(seats, "stand") == :wait
    assert AgentSeat.take(dir |> Path.join("none"), "stand") == :unseated
  end

  @tag scenario: "coding-loop/FR-1954/S2"
  test "a refusal stops every seat until a probe is accepted, then the loops are seated first",
       %{dir: dir} do
    seats = store!(dir, 2, 0.1)
    account = Path.join(dir, "account")

    refusing = fake_cli!(dir, "refusing", @refusal, 1)
    assert {:error, {:limited, _}} = turn(dir, refusing, seats, account)
    assert AgentSeat.refused?(seats)
    assert AgentSeat.take(seats, "lane") == :wait
    assert AgentSeat.take(seats, "loop") == :wait

    assert LimitHold.until(account) != nil
    other = Path.join(dir, "account2")
    assert {:error, {:limited, text}} = turn(dir, fake_cli!(dir, "never", @ok, 0), seats, other)
    assert text =~ "agent session scheduler"

    test = self()

    sleep = fn _ms ->
      assert Probe.accepted?(dir, [limit_wait: 3600],
               pool: Accounts.pool(nil, config_dir: Path.join(dir, "other")),
               agent_opts: [executable: fake_cli!(dir, "answering", @ok, 0)],
               seats: seats
             )

      send(test, {:lane, AgentSeat.take(seats, "lane")})
    end

    loop = AgentSeat.seat(seats, dir, sleep: sleep)
    assert Path.basename(loop) == "seat-0"
    assert_received {:lane, :wait}
    refute AgentSeat.refused?(seats)

    assert {:ok, lane} = AgentSeat.take(seats, "lane")
    assert Path.basename(lane) == "seat-1"
  end

  @tag scenario: "coding-loop/FR-1954/S3"
  test "the wrapper runs the CLI with its arguments and input, keeps its status and frees the seat",
       %{dir: dir} do
    seats = store!(dir, 2, 0.5)
    fake = Path.join(dir, "fake")

    File.write!(fake, """
    #!/bin/sh
    echo "args: $*"
    echo "input: $(cat)"
    echo "seats: $(cat "$LAGRANGE_AGENT_SEATS"/seat-* | cut -d' ' -f1)"
    exit 3
    """)

    File.chmod!(fake, 0o755)
    prompt = Path.join(dir, "prompt")
    File.write!(prompt, "do the task")

    {out, status} =
      System.cmd("sh", ["-c", ~s("$0" lane -- "$1" -p --model x < "$2"), @wrapper, fake, prompt],
        env: [{"LAGRANGE_AGENT_SEATS", seats}],
        stderr_to_stdout: true
      )

    assert status == 3
    assert out =~ "args: -p --model x"
    assert out =~ "input: do the task"
    assert out =~ "seats: lane"
    assert Path.wildcard(Path.join(seats, "seat-*")) == []

    {out, 0} =
      System.cmd(@wrapper, ["lane", "--", "echo", "unseated"],
        env: [{"LAGRANGE_AGENT_SEATS", Path.join(dir, "none")}]
      )

    assert out == "unseated\n"
  end
end
