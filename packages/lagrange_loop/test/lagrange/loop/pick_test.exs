defmodule Lagrange.Loop.PickTest do
  # protects: the provider pick before each turn (coding-loop/FR-185): a
  # started batch stays on its provider; a new batch takes the free provider
  # with the lowest week share, uncalibrated ones last; with no candidate the
  # turn waits naming each provider's reason; a short `:quota` waits and a long
  # one moves the batch; and the pick is a pure function that never picks a
  # held, full, ungranted or misplaced provider.
  use Lagrange.Loop.Case, async: true
  use ExUnitProperties

  alias Lagrange.Loop.Pick

  @now ~U[2026-12-20 12:00:00Z]

  defp row(name, extra \\ []),
    do: Map.merge(%{name: name, kind: :claude_cli, busy: 0, lanes: 1, share: nil}, Map.new(extra))

  @tag scenario: "coding-loop/FR-185/S1"
  test "a repair turn stays on the batch's provider though another has less week used" do
    rows = [row("claude-a", share: 0.1), row("claude-b", share: 0.6, busy: 1)]

    assert Pick.pick(rows, :coder, batch: "claude-b", now: @now) == {:ok, "claude-b"}
    assert Pick.pick(rows, :coder, now: @now) == {:ok, "claude-a"}
  end

  @tag scenario: "coding-loop/FR-185/S2"
  test "the lowest share first, the uncalibrated provider last" do
    rows = [row("claude-a", share: 0.4), row("claude-b", share: 0.1), row("claude-c")]

    assert Pick.pick(rows, :coder, now: @now) == {:ok, "claude-b"}

    full_b = [row("claude-a", share: 0.4), row("claude-b", share: 0.1, busy: 1), row("claude-c")]
    assert Pick.pick(full_b, :coder, now: @now) == {:ok, "claude-a"}

    both = [
      row("claude-a", share: 0.4, busy: 1),
      row("claude-b", share: 0.1, busy: 1),
      row("claude-c")
    ]

    assert Pick.pick(both, :coder, now: @now) == {:ok, "claude-c"}
  end

  @tag scenario: "coding-loop/FR-185/S3"
  test "with no candidate the turn waits naming each provider's reason" do
    rows = [
      row("claude-a", held_until: ~U[2026-12-20 18:00:00Z]),
      row("codex-a", kind: :codex_cli, busy: 1)
    ]

    assert {:wait, reasons} = Pick.pick(rows, :coder, now: @now)
    shown = Map.new(reasons, fn {name, r} -> {name, Pick.shown(r)} end)
    assert shown == %{"claude-a" => "held until 18:00", "codex-a" => "full"}
  end

  @tag scenario: "coding-loop/FR-185/S4"
  @tag subject: "coding-loop/FR-185/S4/the-pick"
  test "a reset within switch_after waits on the same provider" do
    assert Pick.on_quota(DateTime.add(@now, 600, :second), @now, 900) == :wait

    held = [row("claude-a", held_until: DateTime.add(@now, 600, :second)), row("codex-a")]

    assert {:wait, [{"claude-a", {:held, _}}]} =
             Pick.pick(held, :coder, batch: "claude-a", now: @now)

    at_reset = DateTime.add(@now, 600, :second)
    assert Pick.pick(held, :coder, batch: "claude-a", now: at_reset) == {:ok, "claude-a"}
  end

  @tag scenario: "coding-loop/FR-185/S5"
  @tag subject: "coding-loop/FR-185/S5/the-pick"
  test "a reset past switch_after, or none named, moves the batch to the next pick" do
    assert Pick.on_quota(DateTime.add(@now, 5 * 3600, :second), @now, 900) == :switch
    assert Pick.on_quota(nil, @now, 900) == :switch

    rows = [
      row("claude-a", held_until: DateTime.add(@now, 5 * 3600, :second)),
      row("codex-a", kind: :codex_cli)
    ]

    assert Pick.pick(rows, :coder, now: @now) == {:ok, "codex-a"}
  end

  defp gen_row(i) do
    gen all(
          held <- boolean(),
          granted <- boolean(),
          busy <- integer(0..2),
          lanes <- integer(1..2),
          share <- one_of([constant(nil), float(min: 0.0, max: 1.0)]),
          kind <- member_of([:claude_cli, :codex_cli, :api])
        ) do
      %{
        name: "p#{i}",
        kind: kind,
        granted: granted,
        held_until: if(held, do: DateTime.add(@now, 3600, :second)),
        busy: busy,
        lanes: lanes,
        share: share
      }
    end
  end

  @tag scenario: "coding-loop/FR-185/S7"
  property "the same inputs give the same pick, never a held, full, ungranted or misplaced one" do
    check all(
            n <- integer(1..6),
            rows <- fixed_list(Enum.map(1..n, &gen_row/1)),
            role <- member_of([:planner, :coder, :reviewer]),
            placed <-
              one_of([
                constant(nil),
                list_of(member_of([:claude_cli, :codex_cli, :api]), min_length: 1, max_length: 2)
              ])
          ) do
      placement = if placed, do: [{role, [kinds: Enum.uniq(placed)]}]
      opts = [placement: placement, now: @now]
      first = Pick.pick(rows, role, opts)

      assert first == Pick.pick(rows, role, opts)
      assert first == Pick.pick(Enum.shuffle(rows), role, opts) or match?({:wait, _}, first)

      with {:ok, name} <- first do
        r = Enum.find(rows, &(&1.name == name))
        assert r.granted
        assert r.held_until == nil
        assert r.busy < r.lanes
        if placed, do: assert(r.kind in placed)
      end
    end
  end
end
