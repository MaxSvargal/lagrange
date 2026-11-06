# protects: coding-loop/FR-045 the watch deploys a stable base to staging and records it as a ref and a tag
# protects: coding-loop/FR-046 a failed staging deploy rolls back when the new release serves and holds staging deploys only
defmodule Lagrange.Loop.StagingTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Staging, Watch}
  alias Lagrange.Loop.Store.Event

  @ref "refs/deploy/staging"

  # A product whose staging host is `staging`, with one draft change so the
  # watch has a base to read and starts nothing on its own.
  defp product!(dir, staging, extra \\ "") do
    repo!(dir, %{"draft" => unplanned()},
      config: "[staging: #{staging}#{extra}, models: [coder: \"opus\", fallback: \"sonnet\"]]"
    )
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])
  defp tree(root, sha), do: git!(root, ["rev-parse", sha <> "^{tree}"])
  defp ref(root), do: Lagrange.Loop.Git.commit(root, @ref)

  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60, :second)

  # Records H as a loop's landing, at the time the test reads as now.
  defp landed!(root, sha, change \\ "shipped") do
    Ash.create!(
      Event,
      %{repo_root: root, change: change, kind: "landed", data: %{"merge" => sha}},
      action: :record
    )
  end

  defp green!(root, sha, gate \\ "prepush"),
    do:
      :ok =
        Gatehouse.Verdicts.record(root, %{
          tree: tree(root, sha),
          gate: gate,
          status: "ok",
          commit: sha
        })

  # A scripted host: each command the deploy runs is sent to the test with
  # the directory it ran in; `answers` maps a command's head to its output
  # and exit.
  defp host(answers) do
    test = self()

    fn argv, dir, env ->
      send(test, {:ran, argv, dir, env})

      Enum.find_value(answers, {"", 0}, fn {head, answer} ->
        List.starts_with?(argv, head) && answer
      end)
    end
  end

  defp staging_tick(root, answers, opts \\ []) do
    tick(
      root,
      Keyword.merge(
        [staging: Keyword.merge([now: later(31), cmd: host(answers)], opts)],
        Keyword.take(opts, [:start])
      )
    )
  end

  defp ran do
    receive do
      {:ran, argv, dir, env} -> [{argv, dir, env} | ran()]
    after
      0 -> []
    end
  end

  defp deploys(runs), do: for({["mix", "host.deploy" | args], dir, _} <- runs, do: {args, dir})
  defp rollbacks(runs), do: for({["mix", "host.rollback" | args], _, _} <- runs, do: args)

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  defp staging_items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "staging"))

  describe "a failed deploy" do
    test "coding-loop/FR-046/S1 a failed smoke rolls back, holds staging only and asks the orchestrator",
         %{dir: dir} do
      marker = Path.join(dir, "on_wait_ran")

      root =
        product!(
          dir,
          ~s([host: :staging, smoke: ["curl -fs https://staging.example.test/up"]]),
          ", on_wait: \"touch #{marker}\""
        )

      h = head(root)
      landed!(root, h)
      green!(root, h)

      decision =
        staging_tick(root, [{["sh", "-c"], {"curl: (22) 503\n", 22}}])

      runs = ran()
      assert [{["--host", "staging", "--json"], _}] = deploys(runs)
      assert rollbacks(runs) == [["--host", "staging"]]
      assert {:failed, %{step: "smoke"}} = decision.staging
      assert ref(root) == nil
      assert git!(root, ["tag", "-l", "staging-*"]) == ""

      assert Staging.held(root) =~ "staging"
      assert Watch.paused(root) == nil

      assert [item] = staging_items(root)
      assert item.addressee == "orchestrator"
      assert item.data["commit"] == h
      assert item.data["step"] == "smoke"
      assert item.data["command"] == "curl -fs https://staging.example.test/up"
      assert item.data["output"] =~ "503"
      assert item.data["rollback"]["status"] == 0

      refute File.exists?(marker)

      # loops keep running: a change approved after the failure starts
      write!(root, "openspec/changes/next/proposal.md", "# next\n")

      for {path, body} <- [
            {"tasks.md", "## 1. Work\n\n- [ ] 1.1 Do the work {tokens: 1000}\n"},
            {"design.md", "# Design\n"},
            {"contract.yaml", contract_of([])},
            {"specs/x/spec.md", "## ADDED Requirements\n"},
            {".openspec.yaml", "schema: lagrange\nblast_radius: coupled\nstatus: approved\n"}
          ],
          do: write!(root, "openspec/changes/next/" <> path, body)

      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "approve next"])

      next = staging_tick(root, [])
      assert next.start == [["next"]]
      assert {:waiting, reason} = next.staging
      assert reason =~ "hold"
      assert deploys(ran()) == []
      assert length(staging_items(root)) == 1
    end

    test "coding-loop/FR-046/S2 a failed cutover does not roll back and holds until resume",
         %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      decision = staging_tick(root, [{["mix", "host.deploy"], {"cutover failed\n", 1}}])

      runs = ran()
      assert length(deploys(runs)) == 1
      assert rollbacks(runs) == []
      assert {:failed, %{step: "deploy"}} = decision.staging
      assert ref(root) == nil
      assert [item] = staging_items(root)
      assert item.data["rollback"] == nil

      git!(root, ["commit", "-q", "--allow-empty", "-m", "a later landing"])
      landed!(root, head(root))
      green!(root, head(root))

      assert {:waiting, _} = staging_tick(root, []).staging
      assert deploys(ran()) == []
    end

    test "coding-loop/FR-046/S2 exit 3 after the cutover rolls back", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      decision = staging_tick(root, [{["mix", "host.deploy"], {"fail logs\n", 3}}])

      assert rollbacks(ran()) == [["--host", "staging"]]
      assert {:failed, %{step: "deploy"}} = decision.staging
      assert ref(root) == nil
    end

    test "coding-loop/FR-046/S3 the orchestrator lifts the hold and the next watch deploys",
         %{dir: dir} do
      root = product!(dir, ~s([host: :staging, smoke: ["exit 1"]]))
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:failed, _} = staging_tick(root, [{["sh", "-c"], {"", 1}}]).staging
      _ = ran()

      assert {:waiting, _} = staging_tick(root, [{["sh", "-c"], {"", 1}}]).staging
      assert deploys(ran()) == []

      assert loop!(root, ["resume", "--staging", "--by", "orchestrator"]) =~ "lifted 1"
      assert Staging.held(root) == nil
      assert loop!(root, ["log", "--staging"]) =~ ~r/staging_resumed .*by=orchestrator/

      assert {:deployed, %{commit: ^h}} = staging_tick(root, []).staging
      assert length(deploys(ran())) == 1
      assert ref(root) == h
    end

    test "pause --staging holds staging deploys, named by its setter", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      loop!(root, ["pause", "--staging", "--reason", "testing a form"])

      assert {:waiting, reason} = staging_tick(root, []).staging
      assert reason =~ "person"
      assert deploys(ran()) == []
    end
  end
end
