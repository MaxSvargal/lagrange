# protects: coding-loop/FR-797 the watch answers a parked run once when the base changes its change directory; coding-loop/FR-798 a resumed run records what base it got and its turn says so
defmodule Lagrange.Loop.BaseChangedAnswerTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{BaseChanged, Delivery, Runner}
  alias Lagrange.Loop.Store.{Item, TaskRun}

  @scr "openspec/changes/c/scr/001-needs-the-base.md"
  @contract "status: approved\nlevel: platform\nversion: 1\nresources: [App.Stock.Item]\n"
  @contract_ask %{
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "wait",
    "blocked" => %{
      "kind" => "product_question",
      "text" => "request orchestrator approval of contract.yaml",
      "evidence" => "openspec/changes/c/contract.yaml:1"
    }
  }

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp parked_run(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp answer(root, run, script, text) do
    Runner.answer(root, String.slice(run.id, 0, 8), text,
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  defp parked!(dir, answer_step \\ nil, opts \\ []) do
    {ask, opts} = Keyword.pop(opts, :ask, :scr)
    change = %{tasks: tasks(["1.1 Edit `lib/app.ex`"])}
    change = if ask == :contract, do: Map.put(change, :contract, @contract), else: change
    root = repo!(dir, %{"c" => change}, opts)
    test = self()

    answer_step =
      answer_step ||
        %{write: %{"lib/app.ex" => "done\n"}, run: fn r -> send(test, {:prompt, r.prompt}) end}

    first =
      if ask == :contract,
        do: %{write: %{"lib/app.ex" => "wip\n"}, note: @contract_ask},
        else: %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence: needs an approved contract"}}

    steps = [first, answer_step]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    {root, loop, script, parked_run(loop)}
  end

  defp ask_item(root, run) do
    target = "ask:" <> run.id

    Item
    |> Ash.Query.filter(repo_root == ^root and target == ^target)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!()
    |> List.first()
  end

  defp deliver(root, run, script) do
    Delivery.deliver(root, String.slice(run.id, 0, 8),
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  defp approve!(root),
    do:
      land!(
        root,
        "openspec/changes/c/.openspec.yaml",
        "schema: lagrange\nblast_radius: coupled\nstatus: approved\n"
      )

  describe "coding-loop/FR-797" do
    @tag scenario: "coding-loop/FR-797/S1"
    test "an approval landing on the base resumes the run", %{dir: dir} do
      test = self()

      seen = %{
        write: %{"lib/app.ex" => "done\n"},
        run: fn r -> send(test, {:head, git!(r.cwd, ["log", "--format=%H"])}) end
      }

      {root, loop, script, run} = parked!(dir, seen, ask: :contract)
      approved = approve!(root)

      assert [id] = BaseChanged.answer(root, "main")
      assert id == run.id

      item = ask_item(root, run)
      assert item.decided_by == "rule:base-changed"
      assert item.decision =~ String.slice(approved, 0, 8)
      assert item.decision =~ "openspec/changes/c/.openspec.yaml"

      assert [%{data: %{"commit" => ^approved}}] = events(loop, "base_changed")

      assert {:ok, _} = deliver(root, run, script)
      assert_received {:head, log}
      assert log =~ approved
      assert [%{data: %{"commit" => ^approved}}] = events(loop, "base_merged")
    end

    @tag scenario: "coding-loop/FR-797/S2"
    test "a base move outside the change answers nothing", %{dir: dir} do
      {root, loop, _script, run} = parked!(dir, nil, ask: :contract)
      land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert BaseChanged.answer(root, "main") == []

      assert match?(nil, ask_item(root, run)) or is_nil(ask_item(root, run).decision)
      assert events(loop, "base_changed") == []
    end

    @tag scenario: "coding-loop/FR-797/S3"
    test "one answer per base commit", %{dir: dir} do
      again = %{note: @contract_ask}
      {root, loop, script, run} = parked!(dir, again, ask: :contract)
      approve!(root)

      assert [_] = BaseChanged.answer(root, "main")
      assert {:ok, :waiting} = deliver(root, run, script)
      assert Ash.get!(TaskRun, run.id).state == :waiting

      assert BaseChanged.answer(root, "main") == []
      assert BaseChanged.answer(root, "main") == []
      assert [_] = events(loop, "base_changed")
    end

    test "base_changed_answer: is on by default and takes false" do
      assert Lagrange.Loop.Config.validate([])[:base_changed_answer] == true

      assert Lagrange.Loop.Config.validate(base_changed_answer: false)[:base_changed_answer] ==
               false
    end
  end

  describe "coding-loop/FR-10146" do
    @gone ".claude/skills/lagrange-lane-protocol/SKILL.md"

    defp parked_on_gone!(dir) do
      note =
        put_in(
          @contract_ask["blocked"]["text"],
          ~s(one finding failed three times: {"#{@gone}", "red"})
        )

      root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/app.ex`"]), contract: @contract}})
      steps = [%{write: %{"lib/app.ex" => "wip\n"}, note: note}, %{note: @contract_ask}]
      {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], steps)
      {root, loop, parked_run(loop)}
    end

    @tag scenario: "coding-loop/FR-10146/S1"
    test "a base that removed a file the parked red names is answered and merged", %{dir: dir} do
      {root, loop, run} = parked_on_gone!(dir)
      git!(root, ["rm", "-q", @gone])
      git!(root, ["commit", "-q", "-m", "remove the skill"])
      removed = git!(root, ["rev-parse", "HEAD"])

      assert [id] = BaseChanged.answer(root, "main")
      assert id == run.id
      assert ask_item(root, run).decision =~ "removed #{@gone}"
      assert [%{data: %{"commit" => ^removed, "paths" => [@gone]}}] = events(loop, "base_changed")
    end

    @tag scenario: "coding-loop/FR-10146/S2"
    test "a red on a file the base still holds answers nothing", %{dir: dir} do
      {root, loop, _run} = parked_on_gone!(dir)
      land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert BaseChanged.answer(root, "main") == []
      assert events(loop, "base_changed") == []
    end
  end

  describe "coding-loop/FR-798" do
    @tag scenario: "coding-loop/FR-798/S1"
    test "an answer over an unchanged base says so", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      base = git!(root, ["rev-parse", "main"])

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"commit" => ^base, "base" => "main"}}] = events(loop, "base_current")
      assert events(loop, "base_skipped") == []
      assert events(loop, "base_merged") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main at #{String.slice(base, 0, 8)} is already in the branch."
    end

    @tag scenario: "coding-loop/FR-798/S2"
    test "a dirty worktree is named", %{dir: dir} do
      {root, loop, script, run} = parked!(dir, nil, config: "[answer_keeps_uncommitted: false]")
      write!(worktree(loop), "notes.txt", "a person's note\n")
      land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"reason" => reason}}] = events(loop, "base_skipped")
      assert reason =~ "uncommitted changes in notes.txt"
      assert events(loop, "base_current") == []
      assert events(loop, "base_merged") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main was not brought: uncommitted changes in notes.txt"
    end

    test "an answer over a moved base merges it and names both commits", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      landed = land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"commit" => ^landed}}] = events(loop, "base_merged")
      assert events(loop, "base_current") == []
      assert events(loop, "base_skipped") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main at #{String.slice(landed, 0, 8)} was merged into the branch"
    end

    test "a waiting verdict keeps the base commit the run parked on", %{dir: dir} do
      {root, loop, _script, run} = parked!(dir)
      base = git!(root, ["rev-parse", "main"])

      assert [_ | _] = verdicts = events(loop, "verdict")

      assert %{data: %{"base_at_park" => ^base}} =
               verdicts
               |> Enum.filter(&(&1.task_run_id == run.id and &1.data["verdict"] == "waiting"))
               |> List.last()
    end
  end
end
