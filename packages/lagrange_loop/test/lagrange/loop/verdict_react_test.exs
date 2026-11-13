defmodule Lagrange.Loop.VerdictReactTest do
  # protects: coding-loop/FR-355 the reactor acts on each classified row of
  # the verdict stream once, by its class: a load red reruns only its failed
  # steps and a green rerun is a flake, an env red holds the repository
  # until it is repaired, a lost run reruns, a code red opens one item and
  # one fix lane per commit and gate, and an action that did not start is
  # retried by the next pass.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Verdicts, VerdictReact}
  alias Lagrange.Loop.Store.Hold

  @commit String.duplicate("c", 40)

  setup %{dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    {:ok, root: root, stream: Path.join(dir, "verdicts/stream.jsonl")}
  end

  defp red(stream, run, fields) do
    gate = fields["gate"] || "prepush"
    id = "#{gate}:#{@commit}:#{run}"

    verdict =
      Map.merge(
        %{
          "row" => "verdict",
          "id" => id,
          "run" => id,
          "repo" => "demo",
          "gate" => gate,
          "commit" => @commit,
          "status" => "red",
          "failed" => ["affected"],
          "exit" => 1,
          "log" => "/logs/#{run}.log",
          "ended_at" => "2026-11-13T03:00:00Z",
          "load" => 63.0,
          "turns" => 32,
          "rerun_of" => ""
        },
        Map.drop(fields, ["class", "evidence"])
      )

    :ok = Verdicts.append(stream, verdict)

    :ok =
      Verdicts.append(
        stream,
        verdict
        |> Map.take(~w(run repo gate commit failed exit log load turns rerun_of))
        |> Map.merge(%{
          "row" => "classified",
          "id" => id <> "/classified",
          "of" => id,
          "class" => fields["class"],
          "evidence" => fields["evidence"] || "evidence"
        })
      )

    id
  end

  defp green(stream, run, rerun_of) do
    id = "prepush:#{@commit}:#{run}"

    :ok =
      Verdicts.append(stream, %{
        "row" => "verdict",
        "id" => id,
        "run" => id,
        "repo" => "demo",
        "gate" => "prepush",
        "commit" => @commit,
        "status" => "green",
        "failed" => [],
        "exit" => 0,
        "ended_at" => "2026-11-13T03:40:00Z",
        "rerun_of" => rerun_of
      })

    id
  end

  defp tell(pid, message) do
    send(pid, message)
    :ok
  end

  defp fakes(extra \\ []) do
    me = self()

    Keyword.merge(
      [
        queue: fn r -> tell(me, {:queued, r}) end,
        lanes: fn r -> tell(me, {:lane, r.key}) end,
        ledger: fn flakes -> tell(me, {:flakes, flakes}) end,
        config: []
      ],
      extra
    )
  end

  defp pass(ctx, opts \\ fakes()),
    do: VerdictReact.pass([root: ctx.root, stream: ctx.stream] ++ opts)

  defp queued do
    receive do
      {:queued, r} -> [r | queued()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-355/S1"
  test "a load red queues one heavy run of its failed steps on its commit, once", ctx do
    first = red(ctx.stream, "r1", %{"class" => "load", "failed" => ["affected", "canary"]})

    assert [{_, "queued affected, canary on " <> _}] = pass(ctx)

    assert [%{commit: @commit, gate: "prepush", steps: ["affected", "canary"], rerun_of: ^first}] =
             queued()

    assert pass(ctx) == []
    assert queued() == []
  end

  @tag scenario: "coding-loop/FR-355/S2"
  test "a green rerun of a load red is a flake of each rerun step, and the commit is green",
       ctx do
    first = red(ctx.stream, "r1", %{"class" => "load", "failed" => ["affected", "canary"]})
    pass(ctx)
    rerun = green(ctx.stream, "r2", first)

    assert [{_, "flake affected, canary"}] = pass(ctx)
    assert_received {:flakes, flakes}

    assert [
             %{"step" => "affected", "commit" => @commit, "load" => 63.0, "first_run" => ^first},
             %{"step" => "canary", "commit" => @commit, "load" => 63.0, "first_run" => ^first}
           ] = flakes

    assert Enum.all?(flakes, &(&1["rerun"] == rerun))
    assert %{"status" => "green"} = Verdicts.latest(Verdicts.read(ctx.stream), @commit, "prepush")
    assert pass(ctx) == []
  end

  @tag scenario: "coding-loop/FR-355/S3"
  test "an env red holds the repository, names the browser and its install, and reruns once lifted",
       ctx do
    first =
      red(ctx.stream, "r1", %{
        "class" => "env",
        "failed" => ["browser"],
        "exit" => 75,
        "evidence" =>
          "browser: the Playwright browser chromium is not installed; repair: mix lagrange_browser.install"
      })

    assert [{_, "held " <> _}] = pass(ctx)
    assert queued() == []

    assert [hold] = Hold |> Ash.Query.for_read(:active) |> Ash.read!()
    assert hold.repo_root == ctx.root and hold.target == "all" and hold.reason =~ "env"
    assert Lagrange.Loop.Watch.paused(ctx.root)

    assert [item] = Inbox.items(ctx.root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "Playwright browser chromium is not installed"
    assert item.reason =~ "mix lagrange_browser.install"

    assert pass(ctx) == []
    assert queued() == []

    Ash.update!(hold, %{lifted_by: "person"}, action: :lift)

    assert [{_, "queued prepush on " <> _}] = pass(ctx)
    assert [%{steps: nil, rerun_of: ^first}] = queued()
    assert Inbox.items(ctx.root) == []
    assert pass(ctx) == []
    assert queued() == []
  end

  @tag scenario: "coding-loop/FR-355/S4"
  test "two code reds of one commit and gate a minute apart open one item and one fix lane",
       ctx do
    red(ctx.stream, "r1", %{"class" => "code", "failed" => ["affected"]})
    pass(ctx)

    red(ctx.stream, "r2", %{
      "class" => "code",
      "failed" => ["canary"],
      "ended_at" => "2026-11-13T03:01:00Z"
    })

    pass(ctx)

    assert [item] = Inbox.items(ctx.root)
    assert item.key == "verdict:#{@commit}:prepush"
    assert item.reason =~ "affected, canary"
    assert item.reason =~ "/logs/r1.log" and item.reason =~ "/logs/r2.log"
    assert_received {:lane, "verdict:" <> _}
    refute_received {:lane, _}
  end

  @tag scenario: "coding-loop/FR-355/S4"
  test "code reds of one commit in two gates open an item and a fix lane each", ctx do
    red(ctx.stream, "r1", %{"class" => "code"})
    red(ctx.stream, "r1", %{"class" => "code", "gate" => "green-full"})
    pass(ctx)

    assert ctx.root |> Inbox.items() |> Enum.map(& &1.key) |> Enum.sort() ==
             ["verdict:#{@commit}:green-full", "verdict:#{@commit}:prepush"]

    assert_received {:lane, "verdict:" <> _}
    assert_received {:lane, "verdict:" <> _}
  end

  @tag scenario: "coding-loop/FR-355/S5"
  test "a load rerun that could not be queued is queued by the next pass, once", ctx do
    red(ctx.stream, "r1", %{"class" => "load", "failed" => ["affected", "canary"]})

    assert [{_, {:error, :econnrefused}}] =
             pass(ctx, fakes(queue: fn _ -> {:error, :econnrefused} end))

    assert [{_, "queued " <> _}] = pass(ctx)
    assert [%{steps: ["affected", "canary"]}] = queued()
    assert pass(ctx) == []
    assert queued() == []
  end

  test "a lost run is queued again once, and a lane that does not start is retried", ctx do
    red(ctx.stream, "r1", %{"class" => "lost", "status" => "lost", "exit" => nil})
    red(ctx.stream, "r2", %{"class" => "code"})

    assert [{_, "queued prepush on " <> _}, {_, {:error, "down"}}] =
             pass(ctx, fakes(lanes: fn _ -> {:error, "down"} end))

    assert [%{steps: nil}] = queued()
    assert [{_, "opened " <> _}] = pass(ctx)
    assert [_item] = Inbox.items(ctx.root)
  end
end
