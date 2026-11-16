defmodule Lagrange.Loop.StewardShadowTest do
  # protects: coding-loop/FR-497 a shadow pass of the steward decides each
  # entry as an act pass does, the model's pick included, records each
  # decision on standard output and in the decision log, and runs no verb,
  # writes no state, stream row or digest entry, and leaves a hold in place.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.{Digest, HostActions, Pause, Shadow}

  @land [
    id: "land-product",
    action: :land,
    repo: "product",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]
  @converge [
    id: "converge-loop-host",
    action: :converge,
    repo: "product",
    trigger: [row: "verdict", gate: "converge"],
    limits: [roles: ["loop_host"]]
  ]
  @answer [
    id: "answer-overflow",
    action: :answer,
    repo: "product",
    trigger: [row: "ask"],
    limits: [options: ["continue", "split", "rewrite"]]
  ]
  @diff "loop_host: lagrange-react.service changed; firewall: nftables.conf changed"
  @replies [
    converge_check: {:ok, %{host: "staging", roles: ["loop_host", "firewall"], diff: @diff}}
  ]

  setup %{dir: dir} do
    ctx = steward_setup(dir)
    policy!(ctx, [@land, @converge])
    land = green_batch!(ctx, "prepush:batch1:r1", ["lane/a"])
    converge = row!(ctx, %{"row" => "verdict", "id" => "converge:main:r1", "gate" => "converge"})
    {:ok, Map.merge(ctx, %{land: land, converge: converge})}
  end

  defp shadow(ctx, extra \\ []), do: pass(ctx, [shadow: true, replies: @replies] ++ extra)

  defp records(results), do: for({_key, {:shadow, record}} <- results, do: record)

  defp snapshot(ctx),
    do: %{
      stream: File.read(ctx.stream),
      state: File.read(ctx.state),
      inbox: Inbox.items(ctx.root)
    }

  defp refute_verbs do
    for verb <- [:land, :rerun, :deploy, :approve, :converge],
        do: refute_received({:steward, ^verb, _})

    refute_received {:steward, {:answer, _}, _}
  end

  @tag scenario: "coding-loop/FR-497/S1"
  test "a shadow pass would land the batch and escalate the converge, and runs neither", ctx do
    assert [land, converge] = records(shadow(ctx))
    assert_received {:steward, :converge_check, _}
    refute_verbs()

    assert %{entry: "land-product", trigger: id, action: :land, outcome: "would land"} = land
    assert id == ctx.land
    assert land.command == "land on #{ctx.land}"

    assert converge.entry == "converge-loop-host" and converge.trigger == ctx.converge
    assert converge.outcome == "would escalate (outside the policy)"
    assert converge.command == "none"
    assert converge.why =~ "firewall"

    assert [land_row, converge_row] = log_rows(ctx.log)
    assert land_row["what"] == "shadow land: would land"
    assert land_row["why"] =~ "trigger #{ctx.land}; policy entry land-product"
    assert converge_row["what"] == "shadow converge: would escalate (outside the policy)"
    assert converge_row["why"] =~ "firewall"

    for row <- [land_row, converge_row] do
      assert row["evidence"] =~ "shadow: true; nothing ran"
      assert row["evidence"] =~ "Acted-By: steward"
      assert row["undo"] == "nothing ran"
    end
  end

  test "the shadow of the host's land names the land command it would run", ctx do
    trigger = %{"id" => ctx.land, "branches" => "lane/a", "row" => "verdict"}
    actx = %{root: ctx.root, repo: "product", entry: %{}, opts: [actions: HostActions]}

    assert {:ok, %{command: command, result: "would land"}} = Shadow.land(trigger, actx)
    assert command == "mix lagrange.land lane/a --batch a --push"
    assert command == HostActions.command(:land, trigger, actx)
  end

  @tag scenario: "coding-loop/FR-497/S2"
  test "a shadow pass leaves the state, the stream and the inbox as they were", ctx do
    before = snapshot(ctx)
    assert [_, _] = records(shadow(ctx))
    assert snapshot(ctx) == before
    assert Digest.entries(ctx.root, DateTime.utc_now()) == []

    land_key = "land-product|" <> ctx.land
    assert [{^land_key, "land done"}, {_, {:escalated, _}}] = pass(ctx, replies: @replies)
    assert_received {:steward, :land, _}
    refute_received {:steward, :land, _}
    assert [%{"kind" => "outside the policy"}] = Digest.entries(ctx.root, DateTime.utc_now())
  end

  @tag scenario: "coding-loop/FR-497/S3"
  test "the model is asked once and the record names its pick and the answer", ctx do
    policy!(ctx, [@answer])
    ask = row!(ctx, %{"row" => "ask", "id" => "ask:1", "run" => "run-1"})
    replies = [choose: {:ok, "split", %{turns: 1, tokens: 1200}}]

    assert [record] = records(pass(ctx, shadow: true, replies: replies))
    assert_received {:steward, :choose, ^ask}
    refute_received {:steward, :choose, _}
    refute_verbs()

    assert record.outcome == ~s(would answer "split")
    assert record.command == ~s(answer "split" on ask:1)
    assert record.why =~ "1 model turn, 1200 tokens"
    refute File.exists?(ctx.state)
  end

  test "a pick outside the options is the escalation it would make, not a digest entry", ctx do
    policy!(ctx, [@answer])
    row!(ctx, %{"row" => "ask", "id" => "ask:1", "run" => "run-1"})
    replies = [choose: {:ok, "merge", %{turns: 1, tokens: 900}}]

    assert [record] = records(pass(ctx, shadow: true, replies: replies))
    assert record.outcome == "would escalate (outside the policy)"
    assert record.why =~ ~s("merge")
    assert Digest.entries(ctx.root, DateTime.utc_now()) == []
  end

  test "a policy that does not read is one record and no digest entry", ctx do
    File.write!(ctx.policy, "[allow: [[id: \"land-product\", action: :land,]\n")

    assert [record] = records(shadow(ctx))
    assert record.outcome == "would allow nothing"
    assert record.why =~ ctx.policy
    assert Inbox.items(ctx.root) == []
    refute_received {:steward, _, _}
  end

  test "a trigger an earlier act pass took is a skip naming its result", ctx do
    pass(ctx, replies: @replies)
    assert [land, converge] = records(shadow(ctx))
    assert land.outcome == "skip" and land.why == "done earlier: land done"
    assert converge.outcome == "skip" and converge.why == "done earlier: escalated"
  end

  @tag scenario: "coding-loop/FR-497/S4"
  test "a held steward's shadow names the hold first and still decides each entry", ctx do
    :ok = Pause.pause(ctx.root, "orchestrator", "shadow first")

    assert [{"paused", _}] = pass(ctx, replies: @replies)

    assert [held, land, converge] = records(shadow(ctx))
    assert held.outcome =~ "held" and held.outcome =~ "orchestrator"
    assert land.outcome == "would land"
    assert converge.outcome == "would escalate (outside the policy)"
    refute_verbs()
    assert Pause.held(ctx.root) =~ "orchestrator"
  end

  # The command-line case runs the mix task in the fixture repository.
  @tag scenario: "coding-loop/FR-497/S1"
  test "mix lagrange.loop steward --dry-run prints each record and the counts", ctx do
    before = snapshot(ctx)

    out =
      File.cd!(ctx.root, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.run(
            ~w(steward --dry-run --policy #{ctx.policy} --log #{ctx.log})
          )
        end)
      end)

    assert out =~
             "shadow land-product on #{ctx.land}: would land; " <>
               "command: mix lagrange.land lane/a --batch a --push; why: "

    assert out =~ "shadow converge-loop-host on #{ctx.converge}: would escalate (precondition)"

    assert out =~
             "shadow pass: 1 would act, 1 would escalate, 0 would fail, 0 skipped; nothing ran"

    assert snapshot(ctx) == before
    refute File.exists?(ctx.stream <> ".steward")
    assert [_, _] = log_rows(ctx.log)
  end
end
