# protects: coding-loop/FR-12416 a step that waits reads the names of the range alone; coding-loop/FR-12305 a live fix run whose findings are gone from main ends as stale; coding-loop/FR-12247 every movement of main that lands code gets one review, whoever landed it, and each blocking finding ends as a fix run or an inbox item
defmodule Lagrange.Loop.TrainReviewTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Accounts, Inbox, MainRepair, TrainReview}
  alias Lagrange.Loop.Store.{Event, Loop}

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"

  @money %{
    "file" => "lib/till.ex",
    "line" => 1,
    "message" => "the discount is taken twice",
    "input" => "price 100, discount 10: 80, must be 90",
    "fix" => "take it once",
    "severity" => "high",
    "area" => "money",
    "blocking" => true
  }
  @other %{
    "file" => "lib/page.ex",
    "line" => 3,
    "message" => "an empty name crashes the page",
    "area" => "other",
    "blocking" => true
  }
  @note %{"file" => "lib/page.ex", "message" => "a slow read", "blocking" => false}

  defp land!(root, files, subject \\ "Land") do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", subject])
    git!(root, ["rev-parse", "main"])
  end

  defp reviewed(root, kind \\ "train_reviewed") do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^kind)
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end

  defp items(root), do: for(i <- Inbox.rows(root), i.kind == "review", do: i)

  defp review(root, dir, agent, opts \\ []) do
    TrainReview.run(
      root,
      Keyword.merge(
        [
          dir: Path.join(dir, "reviews"),
          config: Lagrange.Loop.Config.load(root),
          pool: Accounts.pool(nil, config_dir: Path.join(dir, "account")),
          agent: Lagrange.Loop.Stand.ScriptedAgent,
          agent_opts: [script: agent]
        ],
        opts
      )
    )
  end

  defp started(test, root) do
    send(test, {:started, root})
    :ok
  end

  # The watch's step with a start that only counts.
  defp step(root, opts \\ []) do
    test = self()
    start = &started(test, &1)
    TrainReview.tick(root, git!(root, ["rev-parse", "main"]), Keyword.put(opts, :start, start))
  end

  @tag scenario: "coding-loop/FR-12247/S1"
  test "a hand landing is reviewed once and its blocking findings end as a fix run and an item",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    test = self()
    start = [start: &started(test, &1)]
    assert tick(root, train_review: start).train_review == :current

    from = git!(root, ["rev-parse", "main"])
    land!(root, %{"lib/till.ex" => "twice"}, "First landing")
    to = land!(root, %{"lib/page.ex" => "page"}, "Second landing")

    assert {:started, %{from: ^from, to: ^to}} = tick(root, train_review: start).train_review
    assert_received {:started, ^root}

    agent = ScriptedAgent.start([verdict("block", [@money, @other, @note])])

    fix = fn root, request ->
      with {:ok, _branch} <- MainRepair.prepare(root, request, &TrainReview.files/1),
           do: {:ok, request.change}
    end

    assert {:reviewed, _} = review(root, dir, agent, fix: fix)

    [request] = ScriptedAgent.requests(agent)
    assert request.prompt =~ "First landing"
    assert request.prompt =~ "Second landing"
    change = "repair-train-" <> String.slice(to, 0, 9)
    [item] = items(root)
    assert item.reason =~ "lib/page.ex:3 an empty name crashes the page"

    assert [%{"from" => ^from, "to" => ^to, "verdict" => "block", "findings" => found} = data] =
             reviewed(root)

    assert Enum.map(found, &{&1["at"], &1["became"]}) == [
             {"lib/till.ex:1", "fix run " <> change},
             {"lib/page.ex:3", "inbox item " <> item.key},
             {"lib/page.ex", "recorded"}
           ]

    assert is_binary(data["model"]) and is_integer(data["tokens"])
    assert tick(root, train_review: start).train_review == :current
    refute_received {:started, _}

    {{:ok, _outcome, loop}, script} =
      run_loop(root, [change], [%{write: %{"lib/till.ex" => "once"}}],
        review: [verdict("pass")],
        from: %{change => "repair/" <> change}
      )

    assert hd(ScriptedAgent.requests(script)).prompt =~ "price 100, discount 10: 80, must be 90"
    assert [%{state: :converged, radius: :critical} | _] = runs(loop)
  end

  test "a fix run that does not start leaves its finding in the inbox", %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    land!(root, %{"lib/till.ex" => "twice"})

    fix = fn _root, _request -> {:error, "no units"} end
    review(root, dir, ScriptedAgent.start([verdict("block", [@money])]), fix: fix)

    assert [%{reason: reason}] = items(root)
    assert reason =~ "the discount is taken twice"
    assert reason =~ "no units"
  end

  @tag scenario: "coding-loop/FR-12247/S2"
  test "a landing its own batch review covers is left out, and one still under review waits",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    covered = land!(root, %{"lib/covered.ex" => "a"})
    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)

    event = fn kind, data ->
      Ash.create!(Event, %{repo_root: root, loop_id: loop.id, kind: kind, data: data},
        action: :record
      )
    end

    event.("task_landed", %{"merge" => covered})
    assert {:waiting, "the loop still reviews" <> _} = step(root)

    event.("batch_reviewed", %{"merge" => covered, "verdict" => "pass"})
    land!(root, %{"lib/by_hand.ex" => "b"})
    assert {:started, %{segments: [{^covered, _}]}} = step(root)

    agent = ScriptedAgent.start([verdict("pass")])
    assert {:reviewed, _} = review(root, dir, agent)
    [request] = ScriptedAgent.requests(agent)
    assert request.prompt =~ "lib/by_hand.ex"
    refute request.prompt =~ "lib/covered.ex"
  end

  @tag scenario: "coding-loop/FR-12247/S5"
  test "the landings of a day get one review", %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    land!(root, %{"lib/first.ex" => "a"})
    assert {:reviewed, _} = review(root, dir, ScriptedAgent.start([verdict("pass")]))

    land!(root, %{"lib/second.ex" => "b", "priv/resource_snapshots/t/1.json" => "{}"})
    third = land!(root, %{"lib/third.ex" => "c"})
    assert {:waiting, "the last review is under a day old"} = step(root)
    refute_received {:started, _}

    tomorrow = DateTime.add(DateTime.utc_now(), 86_500)
    assert {:started, %{to: ^third, segments: [{_, ^third}]}} = step(root, now: tomorrow)

    agent = ScriptedAgent.start([verdict("pass")])
    assert {:reviewed, _} = review(root, dir, agent)
    [request] = ScriptedAgent.requests(agent)
    assert request.prompt =~ "lib/second.ex"
    assert request.prompt =~ "lib/third.ex"
    refute request.prompt =~ "resource_snapshots"
  end

  @tag scenario: "coding-loop/FR-12416/S3"
  test "a step that waits builds no patch of the range", %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    land!(root, %{"lib/first.ex" => "a"})
    assert {:reviewed, _} = review(root, dir, ScriptedAgent.start([verdict("pass")]))
    land!(root, %{"lib/second.ex" => "b"})

    # Git runs the converter for a patch alone, and it fails.
    File.write!(Path.join(root, ".git/info/attributes"), "*.ex diff=refused\n")
    git!(root, ["config", "diff.refused.textconv", "false"])
    assert {:waiting, "the last review is under a day old"} = step(root)
  end

  @tag scenario: "coding-loop/FR-12247/S3"
  test "generated files stay out and a range too large for one session is split by directory",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)

    gatehouse = File.read!(Path.join(root, ".gatehouse.exs"))

    land!(root, %{
      ".gatehouse.exs" =>
        String.replace(
          gatehouse,
          "[\n",
          "[\n  generated: [{\"priv/snapshots/**\", \"mix gen\"}],\n",
          global: false
        )
    })

    step(root)
    big = String.duplicate("line of code\n", 7_000)

    land!(root, %{
      "priv/snapshots/a.json" => "{}",
      "lib/one/a.ex" => big,
      "lib/two/b.ex" => big,
      "lib/three/c.ex" => big <> big
    })

    agent = ScriptedAgent.start([verdict("pass"), verdict("pass"), verdict("pass")])
    assert {:reviewed, data} = review(root, dir, agent)

    prompts = Enum.map(ScriptedAgent.requests(agent), & &1.prompt)
    assert data["sessions"] == 3

    for file <- ~w(lib/one/a.ex lib/two/b.ex lib/three/c.ex),
        do: assert(Enum.count(prompts, &(&1 =~ file)) == 1)

    refute Enum.any?(prompts, &(&1 =~ "priv/snapshots"))
    assert data["unread"] == ["lib/three/c.ex (its diff cut)"]
  end

  @tag scenario: "coding-loop/FR-12247/S4"
  test "a host with no room starts no review, and a landing of prose needs none", %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    from = git!(root, ["rev-parse", "main"])
    land!(root, %{"lib/till.ex" => "twice"})

    assert {:waiting, "waiting: " <> _} = step(root, load_reader: fn -> %{swapped: 9} end)
    refute_received {:started, _}
    assert {:started, %{from: ^from}} = step(root)

    review(root, dir, ScriptedAgent.start([verdict("pass")]))
    land!(root, %{"docs/a.md" => "prose"})
    assert step(root) == :current
    assert [_, %{"verdict" => "none"}] = reviewed(root)
  end

  test "a review with no verdict is tried again after a pause, then becomes one item",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    step(root)
    land!(root, %{"lib/till.ex" => "twice"})
    later = DateTime.add(DateTime.utc_now(), 3600)
    silent = fn -> ScriptedAgent.start(List.duplicate(%{note: %{}}, 6)) end

    assert {:failed, _} = review(root, dir, silent.())
    assert reviewed(root) == []
    assert {:waiting, "the last try" <> _} = step(root)
    assert {:started, _} = step(root, now: later)

    assert {:reviewed, %{"verdict" => "unknown", "unread" => ["lib/till.ex"]}} =
             review(root, dir, silent.())

    assert [%{reason: "main " <> _}] = items(root)
    assert step(root, now: later) == :current
  end

  # A review of `files` whose blocking `findings` became the fix run it returns.
  defp fix_run!(root, dir, files, findings) do
    step(root)
    to = land!(root, files)

    fix = fn root, request ->
      with {:ok, _branch} <- MainRepair.prepare(root, request, &TrainReview.files/1),
           do: {:ok, request.change}
    end

    review(root, dir, ScriptedAgent.start([verdict("block", findings)]), fix: fix)
    "repair-train-" <> String.slice(to, 0, 9)
  end

  @tag scenario: "coding-loop/FR-12305/S1"
  test "a live fix run ends as stale before its next turn once main lost what it repairs",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    second = %{@money | "file" => "lib/tax.ex", "message" => "the tax is lost"}
    files = %{"lib/till.ex" => "twice", "lib/tax.ex" => "no tax"}
    change = fix_run!(root, dir, files, [@money, second])

    repaired = fn _request -> land!(root, %{"lib/till.ex" => "once", "lib/tax.ex" => "taxed"}) end

    {{:ok, :stopped, loop}, script} =
      run_loop(
        root,
        [change],
        [%{run: repaired, write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        land: false,
        from: %{change => "repair/" <> change}
      )

    assert [%{write: %{"lib/b.ex" => "b"}}] = ScriptedAgent.left(script)
    assert [%{state: :converged}, %{state: :failed}] = runs(loop)

    assert [%{data: %{"class" => "stale", "action" => "close", "reason" => reason}}] =
             events(loop, "settled")

    assert reason =~ "lib/till.ex:1, lib/tax.ex:1"
    assert [%{data: %{"by" => "runner", "reason" => ^reason}}] = events(loop, "loop_ended")
  end

  @tag scenario: "coding-loop/FR-12305/S2"
  test "a fix run goes on while main holds one of its findings, or once it landed a task",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    second = %{@money | "file" => "lib/tax.ex", "message" => "the tax is lost"}
    files = %{"lib/till.ex" => "twice", "lib/tax.ex" => "no tax"}
    change = fix_run!(root, dir, files, [@money, second])
    assert TrainReview.stale(root, change, "main") == nil

    land!(root, %{"lib/till.ex" => "once"})
    assert TrainReview.stale(root, change, "main") == nil

    # The line moved to another file, so the defect did too.
    git!(root, ["mv", "lib/tax.ex", "lib/levy.ex"])
    land!(root, %{})
    assert TrainReview.stale(root, change, "main") == nil

    land!(root, %{"lib/levy.ex" => "taxed"})
    assert TrainReview.stale(root, change, "main") =~ "no longer stands"
    assert TrainReview.stale(root, "repair-main-123456789-1", "main") == nil

    Ash.create!(Event, %{repo_root: root, change: change, kind: "task_landed", data: %{}},
      action: :record
    )

    assert TrainReview.stale(root, change, "main") == nil
  end

  @tag scenario: "coding-loop/FR-12305/S2"
  test "a finding with no line is never stale", %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    change = fix_run!(root, dir, %{"lib/till.ex" => "twice"}, [Map.delete(@money, "line")])
    land!(root, %{"lib/till.ex" => "once"})
    assert TrainReview.stale(root, change, "main") == nil
  end
end
