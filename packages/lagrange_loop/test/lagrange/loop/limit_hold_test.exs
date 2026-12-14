defmodule Lagrange.Loop.LimitHoldTest do
  # protects: coding-loop/FR-2168 a weekly refusal of one model family holds only that family's turns
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, LimitHold}
  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Store.Hold

  @account "/home/fam/.claude"
  @config "[config_dir: #{inspect(@account)}]"
  @fixture Path.expand("../../fixtures/loop/streams/limit_seven_day_opus.jsonl", __DIR__)

  setup do
    LagrangeTestKit.Env.with_env(%{"CLAUDE_CONFIG_DIR" => @account})
  end

  defp refused(type) do
    events =
      @fixture
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    fn _request ->
      reset = System.os_time(:second) + 2 * 86_400

      Enum.map(events, fn
        %{"type" => "rate_limit_event"} = event ->
          event
          |> put_in(["rate_limit_info", "resetsAt"], reset)
          |> put_in(["rate_limit_info", "rateLimitType"], type)

        event ->
          event
      end)
    end
  end

  defp targets, do: Hold |> Ash.read!() |> Enum.map(& &1.target) |> Enum.uniq() |> Enum.sort()

  defp changes do
    %{
      "a" => %{
        tasks:
          tasks([
            "1.1 Edit `lib/a.ex` for `fixture-x/FR-1/S1` {tier: deep}",
            "1.2 Edit `lib/b.ex` {tier: standard}"
          ])
      },
      "b" => %{tasks: tasks(["1.1 Edit `lib/c.ex` {tier: standard}"])}
    }
  end

  test "the family comes from the event's type" do
    assert %{kind: :quota, family: "opus"} = Stream.limit(refused("seven_day_opus").(nil))
    assert %{family: nil} = Stream.limit(refused("seven_day").(nil))
  end

  @tag scenario: "coding-loop/FR-2168/S1"
  test "an opus weekly refusal skips its change and leaves another change's sonnet task running",
       %{dir: dir} do
    root = repo!(dir, changes(), config: @config)

    steps = [
      %{replay: refused("seven_day_opus")},
      %{write: %{"lib/c.ex" => "ok"}}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["a", "b"], steps)

    assert targets() == ["limit:#{@account}@opus"]

    assert [{"opus", "high"}, {"sonnet", "medium"}] =
             for(r <- ScriptedAgent.requests(script), do: {r.model[:model], r.model[:effort]})

    skipped = for e <- events(loop, "skipped"), do: {e.change, e.data["task"], e.data["reason"]}
    assert [{"a", "1.2", reason}] = Enum.filter(skipped, &(elem(&1, 0) == "a"))
    assert reason =~ "held by limit:#{@account}@opus until "

    assert [%{data: %{"family" => "opus", "kind" => "quota"}}] = events(loop, "limit_hold")
  end

  @tag scenario: "coding-loop/FR-2168/S2"
  test "an account-wide weekly refusal holds every model", %{dir: dir} do
    root = repo!(dir, changes(), config: @config)

    {{:ok, :waiting, _loop}, script} =
      run_loop(root, ["a", "b"], [%{replay: refused("seven_day")}])

    assert targets() == ["limit:#{@account}"]
    assert length(ScriptedAgent.requests(script)) == 1
  end

  @tag scenario: "coding-loop/FR-2168/S3"
  test "a family no entry runs holds the account" do
    notify = fn _ -> :ok end
    call = fn -> {@account, {:ok, %{events: refused("seven_day_fable").(nil)}}} end
    held = fn -> {@account, {:error, {:limited, "held"}}} end
    calls = :counters.new(1, [])

    guarded = fn ->
      :counters.add(calls, 1, 1)
      if :counters.get(calls, 1) == 1, do: call.(), else: held.()
    end

    LimitHold.guard(guarded, 60, notify, ["opus", "sonnet", "haiku"])
    assert targets() == ["limit:#{@account}"]
  end

  @tag scenario: "coding-loop/FR-2168/S5"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "an account held only for opus still takes a sonnet turn", %{tmp_dir: tmp_dir} do
    tomorrow = DateTime.utc_now() |> DateTime.add(86_400) |> DateTime.truncate(:second)
    LimitHold.place(@account <> "@opus", tomorrow, "quota", "loop")

    assert DateTime.compare(LimitHold.until(@account, "claude-opus-4-1"), tomorrow) == :eq
    assert LimitHold.until(@account, "sonnet") == nil
    assert LimitHold.until(@account) == nil

    pool = Accounts.pool(nil, config_dir: @account)
    request = %{model: [model: "sonnet"], cwd: tmp_dir, resume: nil, env: []}

    assert {:ok, %{events: []}} =
             Accounts.turn(request, fn _ -> {:ok, %{events: []}} end,
               pool: pool,
               limit_wait: 60,
               notify: fn _ -> :ok end
             )
  end

  test "config load refuses an account directory with @", %{dir: dir} do
    root = repo!(dir, %{}, config: ~s([config_dir: "/home/x@opus/.claude"]))
    assert_raise ArgumentError, ~r/may not contain @/, fn -> Lagrange.Loop.Config.load(root) end
  end
end
