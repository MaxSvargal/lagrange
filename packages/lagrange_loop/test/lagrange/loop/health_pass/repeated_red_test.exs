defmodule Lagrange.Loop.HealthPass.RepeatedRedTest do
  # protects: coding-loop/FR-12242 three finished reds in a row of two changes with one
  # first-error signature, outside the changes' files, are one gate:repeat:REPO alert
  # that the next green run closes.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, HealthPass, Inbox}
  alias Lagrange.Loop.Store.Event

  @log Path.expand("../../../fixtures/verdict_corpus/1222-dep-rebar.log", __DIR__)

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), none: Path.join(dir, "none.tsv")}
  end

  defp run!(root, change, data \\ %{}) do
    red = %{
      "class" => "harness",
      "cause" => "cold-build",
      "outcome" => "harness",
      "signature" => "aaaaaaaaaaaa",
      "first_error" => "can't find include file \"x.hrl\"",
      "outside" => true,
      "log" => "/gates/#{change}.log",
      "route" => %{"place" => "remote", "seat" => "check-#{change}"}
    }

    Ash.create!(
      Event,
      %{repo_root: root, change: change, kind: "gate_run", data: Map.merge(red, data)},
      action: :record
    )
  end

  defp green!(root, change),
    do: run!(root, change, %{"class" => "green", "outcome" => "green", "signature" => nil})

  defp pass(ctx) do
    HealthPass.run(ctx.root,
      log: ctx.none,
      units: nil,
      config: [],
      main: ctx.root,
      verdicts: nil,
      channel: fn _ -> :ok end
    )
  end

  defp repeated(ctx), do: Enum.filter(pass(ctx).findings, &(&1.key =~ ~r/^gate:repeat:/))

  defp alerts(root),
    do: for(i <- Inbox.items(root), i.kind == "alert", i.key =~ "gate:repeat:", do: i)

  @tag scenario: "coding-loop/FR-12242/S4"
  test "three alike of two changes are one alert that the next green closes", ctx do
    for change <- ~w(a a b), do: run!(ctx.root, change)

    assert [finding] = repeated(ctx)
    assert finding.key == "gate:repeat:" <> HealthPass.repository(ctx.root)
    assert finding.evidence == "/gates/a.log"

    for part <- ["3 gate runs", "aaaaaaaaaaaa", "x.hrl", "changes a, b", "seats check-a, check-b"],
        do: assert(finding.cause =~ part)

    run!(ctx.root, "c", %{"signature" => "bbbbbbbbbbbb"})
    assert [_still_open] = repeated(ctx)
    assert [_one] = alerts(ctx.root)

    green!(ctx.root, "c")
    assert repeated(ctx) == []
    assert alerts(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-12242/S5"
  test "two alike, a green between, one change alone and a capped run are none", ctx do
    for change <- ~w(a b), do: run!(ctx.root, change)
    assert repeated(ctx) == [], "two alike"

    run!(ctx.root, "c", %{"outcome" => "capped"})
    assert repeated(ctx) == [], "a capped run is not finished"

    green!(ctx.root, "a")
    run!(ctx.root, "c")
    assert repeated(ctx) == [], "a green between"

    green!(ctx.root, "a")
    for _ <- 1..3, do: run!(ctx.root, "a")
    assert repeated(ctx) == [], "one change three times"
  end

  @tag scenario: "coding-loop/FR-12242/S6"
  test "a lint red counts only when its error is in no file of its change", ctx do
    lint = %{"class" => "lint", "cause" => "format", "outcome" => "red_agent"}
    for change <- ~w(a b c), do: run!(ctx.root, change, Map.put(lint, "outside", false))
    assert repeated(ctx) == []

    for change <- ~w(a b c), do: run!(ctx.root, change, lint)
    assert [%{cause: cause}] = repeated(ctx)
    assert cause =~ "lint format"
  end

  @tag scenario: "coding-loop/FR-12242/S7"
  test "a broken dependency goes from the gate log to the alert and reaches no coder", %{
    dir: dir,
    none: none
  } do
    root =
      repo!(Path.join(dir, "e2e"), %{
        "a" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])},
        "b" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}
      })

    broken = fn d, _gate, _base, _opts ->
      if Enum.any?(~w(a b), &File.exists?(Path.join(d, "lib/#{&1}.ex"))),
        do: @log |> File.read!() |> Gate.parse(1) |> Map.merge(%{exit: 1, log: @log}),
        else: check(d)
    end

    for change <- ~w(a b) do
      {{:ok, :waiting, _loop}, script} =
        run_loop(root, [change], [%{write: %{"lib/#{change}.ex" => change}}],
          check: broken,
          refetch: fn _ -> :ok end,
          waits: [load: fn -> 0 end, budget: 1, sleep: fn _ -> :ok end]
        )

      assert [_one_turn] = ScriptedAgent.requests(script)
    end

    pass(%{root: root, none: none})
    assert [alert] = alerts(root)
    assert alert.addressee == "orchestrator"
    assert alert.reason =~ ~s(can't find include file "yamerl_nodes.hrl")
    assert alert.reason =~ "changes a, b"
    assert alert.evidence == @log
  end
end
