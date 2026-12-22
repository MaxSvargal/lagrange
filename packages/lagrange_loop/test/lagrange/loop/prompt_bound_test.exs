# protects: coding-loop/FR-279 no prompt the loop sends grows with the repository, a log, a diff or a note
defmodule Lagrange.Loop.PromptBoundTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{
    Accounts,
    Finish,
    Git,
    Handoff,
    MainRepair,
    Pack,
    Prompt,
    Review,
    Tasks,
    Turn
  }

  # At the 2.2 bytes a token of the densest prompt and the 22,000 tokens of tools, system
  # prompt and project rules a session opens with, 40,000 bytes open under 40,000 tokens.
  @limit 40_000
  @change "repair-main-abc123def-1"
  @proving "/home/gate/prepush/resher/"
  @failing for n <- 1..3, do: "test/shop/part_#{n}_test.exs"

  setup %{dir: dir} do
    root = repo!(dir, %{}, files: Map.new(@failing, &{&1, "x\n"}))
    base = git!(root, ["rev-parse", "main"])

    grow!(
      root,
      dir,
      "main",
      for(n <- 1..4000, do: {"Land the lane of part #{n} of the shop", []})
    )

    request = %{sha: "abc123def4567890", log: check_log!(dir), base: "main", change: @change}
    {:ok, branch} = MainRepair.prepare(root, request)
    wide = for n <- 1..3000, do: "lib/shop/area_#{rem(n, 200)}/part_#{n}.ex"
    grow!(root, dir, branch, [{"Change every part", wide}])
    git!(root, ["switch", "-q", branch])

    {:ok, root: root, base: base, wide: wide}
  end

  defp grow!(root, dir, branch, commits) do
    stream = Path.join(dir, "import")
    tip = git!(root, ["rev-parse", branch])

    body =
      for {{subject, paths}, n} <- Enum.with_index(commits) do
        [
          "commit refs/heads/#{branch}\ncommitter A <a@example.com> 1700000000 +0000\n",
          "data #{byte_size(subject)}\n#{subject}\n",
          if(n == 0, do: "from #{tip}\n", else: ""),
          for(path <- paths, do: "M 100644 inline #{path}\ndata 12\ntenant_id: 1\n")
        ]
      end

    File.write!(stream, body)

    {_, 0} =
      System.cmd("sh", ["-c", ~s(git fast-import --quiet --force < "$1"), "sh", stream], cd: root)

    git!(root, ["reset", "-q", "--hard"])
  end

  # 2 MB whose tail repeats each failing file, coloured and under the proving checkout.
  defp check_log!(dir) do
    log = Path.join(dir, "check.log")
    noise = String.duplicate("a line of a check log that names nothing\n", 50_000)

    failures =
      for _ <- 1..5, file <- @failing, do: "  1) test it\n     \e[31m#{@proving}#{file}:12\e[0m\n"

    File.write!(log, [noise | failures])
    log
  end

  defp findings do
    for n <- 1..1360,
        do: %{
          step: "test",
          file: "lib/p#{n}.ex",
          line: n,
          message: "broken #{n} " <> String.duplicate("x", 3000),
          fix: "mend it"
        }
  end

  defp prompts(ctx) do
    %{root: root, base: base, wide: wide} = ctx
    [task] = Tasks.all(root, @change)
    config = [session_tokens: 220_000, soft_share: 0.8]
    fields = Prompt.fields(root, task, config, [model: "opus"], 0)
    huge = String.duplicate("a long tale of it ", 12_000)
    note = %{"done" => huge, "fragile" => "thin", "next" => "write b", "stable_files" => wide}

    coder = %{
      task: task,
      skill: nil,
      fixed: fields,
      findings: findings(),
      brief: Handoff.brief(root, @change, task.text),
      handoff: Handoff.build(root, @change, base, findings(), note),
      pack: Pack.build(root, %{task | paths: wide}, red: huge),
      stall: %{"loop" => "l", "task" => "1.1", "finding" => huge, "base" => "a", "head" => "b"},
      gate_red: %{"command" => "mix x", "exit" => 1, "output" => huge},
      switch: %{change: @change, branch: "b", files: wide},
      notes: List.duplicate(huge, 30),
      rules: List.duplicate(huge, 8)
    }

    failure = %{findings: findings(), files: wide, failing: ["test"]}
    first = %{coder | findings: [], notes: [], switch: nil, stall: nil}
    split = %{fields: fields, first: "1.1.1", cap: 40_000}
    conflict = %{kind: "merge", paths: wide}
    answer = Turn.Answer.prompt(task, %{fixed: fields, text: huge, file: "scr/1.md"})
    repair = Finish.repair_task(@change, :review, findings(), 1)

    [
      first: Turn.First.prompt(task, %{ctx: first}),
      first: Turn.First.prompt(repair, %{ctx: %{first | task: repair}}),
      next: Turn.Next.prompt(task, %{ctx: %{coder | gate_red: nil, stall: nil}}),
      continue: Turn.Continue.prompt(task, %{ctx: coder, note: note}),
      repair: Turn.Repair.prompt(task, %{fields: fields, findings: findings(), last: huge}),
      restart: Turn.Restart.prompt(task, %{ctx: coder, failure: failure}),
      escalate: Turn.Escalate.prompt(task, %{ctx: coder, failure: failure}),
      blocked: Turn.Blocked.prompt(task, %{fields: fields, rule: huge}),
      answer: answer,
      answer: Turn.Answer.prompt(task, %{overflow: note, ctx: coder, text: huge, file: nil}),
      rewrite:
        Turn.Rewrite.prompt(task, %{ctx: coder, notes: List.duplicate(note, 9), reason: huge}),
      merge:
        Turn.Merge.prompt(task, %{fields: fields, base: "main", worktree: root, paths: wide}),
      conflict:
        Turn.Conflict.prompt(task, %{
          prompt: answer,
          conflict: conflict,
          worktree: root,
          brings: "main",
          ref: "r"
        }),
      plan_split: Turn.PlanSplit.prompt(task, Map.put(split, :note, note)),
      plan_split:
        Turn.PlanSplit.prompt(Map.put(task, :estimate, 9), Map.put(split, :presplit, 9)),
      brief: Turn.Brief.prompt(task, %{fields: fields, missing: ["file path"]}),
      review: Turn.Review.prompt(task, %{prompt: Finish.prompt(root, @change, base)}),
      gate: Turn.Gate.prompt(task, %{}),
      weekly: weekly(ctx)
    ]
  end

  defp weekly(ctx) do
    reviews = Path.join(ctx.dir, "_loop/reviews")
    daily = Path.join(reviews, "daily")
    File.mkdir_p!(daily)
    File.mkdir_p!(Path.join(reviews, "weekly"))
    report = String.duplicate("- idle_minutes: 7\n", 10_000)
    for d <- 10..16, do: File.write!(Path.join(daily, "2026-12-#{d}.md"), report)
    File.write!(Path.join(reviews, "weekly/2026-12-10.census.tsv"), report)
    script = ScriptedAgent.start([%{write: %{"REVIEW.md" => "## Tests\n"}}])

    Review.run(:weekly,
      root: ctx.root,
      dir: reviews,
      now: ~U[2026-12-17 06:00:00Z],
      agent: ScriptedAgent,
      agent_opts: [script: script],
      pool: Accounts.pool(nil, config_dir: Path.join(ctx.dir, "account"))
    )

    [request] = ScriptedAgent.requests(script)
    request.prompt
  end

  @tag scenario: "coding-loop/FR-279/S3"
  test "every prompt kind stays in its bound on a grown repository", ctx do
    prompts = prompts(ctx)
    assert Turn.Registry.names([]) -- Keyword.keys(prompts) == []

    sizes = for {kind, prompt} <- prompts, do: {kind, byte_size(prompt)}
    assert Enum.filter(sizes, fn {_, size} -> size > @limit end) == []
    assert Enum.all?(prompts, fn {_, prompt} -> String.valid?(prompt) end)
  end

  @tag scenario: "coding-loop/FR-033/S7"
  test "the handoff lists the branch's newest 20 commits and names the command for the rest",
       ctx do
    handoff = Handoff.build(ctx.root, @change, ctx.base, [], %{"next" => "write b"})
    [_, log] = String.split(handoff, "Branch log since the base:\n")
    [log, _] = String.split(log, "\n\nTicked tasks:")
    lines = String.split(log, "\n")

    assert length(lines) == 21
    assert hd(lines) =~ "Change every part"

    assert List.last(lines) =~
             "and 3982 more: `git log --oneline --first-parent #{ctx.base}..HEAD`"

    assert handoff =~ ~s(Last closing note:\n{"next":"write b"})
  end

  @tag scenario: "coding-loop/FR-10471/S1"
  test "a repair's check command names each failing file once, as a file of the tree", ctx do
    [task] = Tasks.all(ctx.root, @change)

    fields = %{
      Prompt.fields(ctx.root, task, [session_tokens: 1, soft_share: 1], [], 0)
      | skill: nil
    }

    prompt = Prompt.first(%{task: task, skill: nil, fixed: fields, brief: "", handoff: ""})

    assert [_, files] = Regex.run(~r/Your check: `mix test ([^`]*)`/, prompt)
    assert files |> String.split(" ") |> Enum.sort() == @failing
    for file <- @failing, do: assert(Git.run!(ctx.root, ["ls-files", file]) == file)
    refute prompt =~ "\e"
    refute prompt =~ "31m"
    refute prompt =~ @proving
    assert [_] = Regex.scan(~r/^.*Failing test files: .*$/m, prompt)
  end
end
