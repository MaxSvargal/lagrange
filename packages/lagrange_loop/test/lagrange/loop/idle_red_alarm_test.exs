defmodule Lagrange.Loop.IdleRedAlarmTest do
  # protects: coding-loop/FR-356 a red that stands 15 minutes while nothing
  # works on its repository raises one alert, then one an hour, and stops
  # on a later green row of its gate; work in flight is not idle; the
  # reactor pings its dead-man check every five minutes so a dead reactor
  # is reported without the host.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{IdleRedAlarm, Verdicts, VerdictReact}

  @main String.duplicate("a", 40)
  @later String.duplicate("b", 40)

  setup %{dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    # 03:00 of each test is now, so an item the reactor opens stands from then.
    t0 = DateTime.utc_now() |> DateTime.truncate(:second)
    {:ok, root: root, stream: Path.join(dir, "verdicts/stream.jsonl"), t0: t0}
  end

  # A wall-clock label of the scenario, as a time: 03:00 is the test's start.
  defp at(ctx, hh_mm) do
    [h, m] = hh_mm |> String.split(":") |> Enum.map(&String.to_integer/1)
    DateTime.add(ctx.t0, (h - 3) * 3600 + m * 60)
  end

  defp iso(ctx, hh_mm), do: ctx |> at(hh_mm) |> DateTime.to_iso8601()

  defp row(ctx, id, fields) do
    [gate, commit, _] = String.split(id, ":")

    row =
      Map.merge(
        %{
          "row" => "verdict",
          "id" => id,
          "run" => id,
          "repo" => "demo",
          "gate" => gate,
          "commit" => commit,
          "status" => "red",
          "failed" => ["affected"],
          "exit" => 1,
          "log" => "/logs/#{commit}.log",
          "ended_at" => iso(ctx, "03:00"),
          "rerun_of" => ""
        },
        fields
      )

    :ok = Verdicts.append(ctx.stream, row)
    id
  end

  defp classified(stream, of, class) do
    :ok =
      Verdicts.append(stream, %{
        "row" => "classified",
        "id" => of <> "/classified",
        "of" => of,
        "class" => class,
        "repo" => "demo",
        "gate" => "prepush",
        "commit" => @main,
        "failed" => ["affected"],
        "evidence" => "evidence"
      })
  end

  defp tell(pid, message) do
    send(pid, message)
    :ok
  end

  defp check(ctx, now, extra \\ []) do
    me = self()

    IdleRedAlarm.check(
      [
        root: ctx.root,
        stream: ctx.stream,
        now: at(ctx, now),
        send: fn a -> tell(me, {:alert, a}) end,
        ping: fn -> tell(me, :ping) end
      ] ++ extra
    )
  end

  @tag scenario: "coding-loop/FR-356/S1"
  test "a code red standing idle from 03:00 alerts once at 03:15 and not again before 04:15",
       ctx do
    id = row(ctx, "prepush:#{@main}:r1", %{})
    classified(ctx.stream, id, "code")
    # Starting the lane failed: the reactor opened the item and recorded no lane.
    VerdictReact.pass(
      root: ctx.root,
      stream: ctx.stream,
      config: [],
      lanes: fn _ -> {:error, "lane starter down"} end
    )

    assert check(ctx, "03:14") == []

    assert [%{key: ^id, text: text}] = check(ctx, "03:15")
    assert text =~ "demo" and text =~ "prepush" and text =~ @main and text =~ "/logs/#{@main}.log"

    for t <- ["03:16", "03:45", "04:14"], do: assert(check(ctx, t) == [])
    assert [%{key: ^id}] = check(ctx, "04:15")
  end

  @tag scenario: "coding-loop/FR-356/S2"
  test "a load red whose rerun is queued is not idle", ctx do
    id = row(ctx, "prepush:#{@main}:r1", %{})
    classified(ctx.stream, id, "load")
    VerdictReact.pass(root: ctx.root, stream: ctx.stream, config: [], queue: fn _ -> :ok end)

    for t <- ["03:15", "03:30", "04:30"], do: assert(check(ctx, t) == [])
  end

  test "a run in flight is not idle", ctx do
    row(ctx, "prepush:#{@main}:r1", %{})

    :ok =
      Verdicts.append(ctx.stream, %{
        "row" => "started",
        "id" => "prepush:#{@later}:r2/started",
        "run" => "prepush:#{@later}:r2"
      })

    assert check(ctx, "03:30") == []
  end

  @tag scenario: "coding-loop/FR-356/S3"
  test "a green prepush of a later main stops the hourly alert", ctx do
    row(ctx, "prepush:#{@main}:r1", %{})
    assert [_] = check(ctx, "03:15")

    row(ctx, "prepush:#{@later}:r2", %{
      "status" => "green",
      "failed" => [],
      "exit" => 0,
      "ended_at" => iso(ctx, "03:50")
    })

    for t <- ["04:15", "05:15"], do: assert(check(ctx, t) == [])

    refute Map.has_key?(
             VerdictReact.state(ctx.stream <> ".react")["alarms"],
             "prepush:#{@main}:r1"
           )
  end

  test "a green row of another gate does not clear the alarm", ctx do
    row(ctx, "prepush:#{@main}:r1", %{})
    row(ctx, "serve:#{@later}:r2", %{"status" => "green", "failed" => [], "exit" => 0})

    assert [_] = check(ctx, "03:15")
  end

  @tag scenario: "coding-loop/FR-356/S4"
  test "the reactor pings every five minutes, so a stopped one misses the check's grace", ctx do
    for t <- ["03:00", "03:02", "03:05", "03:09", "03:10"], do: check(ctx, t)

    pings = for _ <- 1..3, do: assert_received(:ping)
    assert length(pings) == 3
    refute_received :ping

    # The dead-man check (period 5 minutes, grace 5) reports a reactor whose
    # last ping, at 03:10, is ten minutes old at 03:20, as healthchecks does.
    last = VerdictReact.state(ctx.stream <> ".react")["pinged"]
    assert {:ok, last, _} = DateTime.from_iso8601(last)
    assert DateTime.diff(at(ctx, "03:20"), last) >= 10 * 60
    assert DateTime.diff(at(ctx, "03:14"), last) < 10 * 60
  end

  @tag scenario: "coding-loop/FR-580/S1"
  test "a no_output item is sent while runs are in flight, then hourly; a stall item is not",
       ctx do
    for {kind, key} <- [{"no_output", "no_output:product"}, {"stall", "stall:product"}] do
      Lagrange.Loop.Inbox.open(ctx.root, %{
        kind: kind,
        addressee: "orchestrator",
        key: key,
        reason: "#{kind} of product",
        evidence: "mix lagrange.loop status"
      })
    end

    :ok =
      Verdicts.append(ctx.stream, %{
        "row" => "started",
        "id" => "prepush:#{@later}:r2/started",
        "run" => "prepush:#{@later}:r2"
      })

    busy = [busy: fn _ -> true end]

    assert [%{key: "item:" <> _, text: first}] = check(ctx, "03:00", busy)
    assert first =~ "no_output of product"
    assert check(ctx, "03:30", busy) == []
    assert [%{text: third}] = check(ctx, "04:01", busy)
    assert third =~ "no_output of product"
    refute_received {:alert, %{text: "stall" <> _}}
  end
end
