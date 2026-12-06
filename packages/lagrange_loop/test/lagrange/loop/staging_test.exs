# protects: coding-loop/FR-045 the watch deploys a stable base to staging and records it as a ref and a tag
# protects: coding-loop/FR-046 a failed staging deploy rolls back when the new release serves and holds staging deploys only
# protects: coding-loop/FR-309 the staging deploy runs the product's command
# protects: coding-loop/FR-398 the staging deploy builds and installs a release
# protects: coding-loop/FR-399 a failed build or install holds staging without a rollback
# protects: coding-loop/FR-400 the release setting refuses what cannot deploy
# protects: coding-loop/FR-320 the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing
# protects: coding-loop/FR-1987 a staging release is skipped where the host has no lagrange-serve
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

      if List.starts_with?(argv, ["mix", "host.deploy"]),
        do:
          send(
            test,
            {:worktree, git!(dir, ["rev-parse", "HEAD"]), Lagrange.Loop.Git.changed(dir)}
          )

      Enum.find_value(answers, {"", 0}, fn {head, answer} ->
        List.starts_with?(argv, head) && answer
      end)
    end
  end

  # One watch tick; when it started the prepush of a head, the grade is
  # awaited and the verdict read by the tick after it.
  defp staging_tick(root, answers, opts \\ []) do
    first = watch_tick(root, answers, opts)

    case first.staging do
      {:waiting, "prepush runs on " <> _} ->
        graded!(root)
        watch_tick(root, answers, opts)

      _ ->
        first
    end
  end

  defp watch_tick(root, answers, opts) do
    tick(
      root,
      Keyword.merge(
        [staging: Keyword.merge([now: later(31), cmd: host(answers), served?: true], opts)],
        Keyword.take(opts, [:start])
      )
    )
  end

  defp graders(root),
    do:
      for(
        {Staging, ^root, head} = name <- :global.registered_names(),
        pid <- [:global.whereis_name(name)],
        is_pid(pid),
        do: {head, pid}
      )

  defp graded!(root) do
    for {_head, pid} <- graders(root) do
      ref = Process.monitor(pid)
      assert_receive {:DOWN, ^ref, :process, ^pid, _}, 60_000
    end

    :ok
  end

  # A grade that reports its start and passes once the test releases it.
  defp held_grade do
    test = self()

    fn dir ->
      send(test, {:grading, git!(dir, ["rev-parse", "HEAD"]), self()})

      receive do
        :release -> %{passed: true, failing: [], findings: []}
      end
    end
  end

  def count_query(_event, _measurements, _meta, test), do: send(test, :query)

  defp queries do
    receive do
      :query -> 1 + queries()
    after
      0 -> 0
    end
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

  @digest "4f1c2a9e0b7d"
  @deployed [
    {["mix", "host.deploy"], {~s({"status":"ok","item":"digest","detail":"#{@digest}"}\n), 0}}
  ]

  defp tag(root, name), do: git!(root, ["tag", "-l", "--format=%(contents)", name])
  defp today, do: Calendar.strftime(later(31), "%Y-%m-%d")

  # A grader that reports the commit it ran on and answers `passed`; a red
  # answer names a failing step, as a gate run that graded the tree does.
  defp grader(passed) do
    test = self()

    fn dir ->
      send(test, {:graded, git!(dir, ["rev-parse", "HEAD"])})

      if passed,
        do: %{passed: true, failing: [], findings: []},
        else: %{
          passed: false,
          failing: ["format"],
          findings: [%{step: "format", message: "lib/a.ex is not formatted"}]
        }
    end
  end

  # A `mix gatehouse.run` stand-in: in a checkout without `deps/` it fails
  # before any step as mix does, else it passes one step.
  @gate_script """
  #!/bin/sh
  if [ ! -d deps ]; then
    echo 'Unchecked dependencies for environment test:'
    echo '* jason (Hex package)'
    echo '  the dependency is not available, run "mix deps.get"'
    exit 1
  fi
  echo '{"name":"format","status":"ok","findings":[]}'
  """

  defp mix_gate(dir) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, @gate_script)
    File.chmod!(path, 0o755)
    test = self()

    fn scratch ->
      send(test, {:graded, git!(scratch, ["rev-parse", "HEAD"])})
      Lagrange.Loop.Gate.check(scratch, "prepush", "main", command: [path])
    end
  end

  # The scripted host, where `mix deps.get` also fills `deps/` as mix does.
  defp fetching(answers) do
    run = host(answers)

    fn argv, dir, env ->
      if argv == ["mix", "deps.get"], do: File.mkdir_p!(Path.join(dir, "deps"))
      run.(argv, dir, env)
    end
  end

  defp prepared(runs, dir),
    do:
      for(
        {["mix" | args], ^dir, env} <- runs,
        {"MIX_ENV", "test"} in env,
        do: Enum.join(args, " ")
      )

  describe "a stable base" do
    @tag scenario: "coding-loop/FR-045/S1"
    test "coding-loop/FR-045/S1 a quiet green base deploys and is recorded as the ref and a tag",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:deployed, %{commit: ^h}} = staging_tick(root, @deployed).staging

      assert [{["--host", "staging", "--json"], _dir}] = deploys(ran())
      assert_received {:worktree, ^h, []}
      refute_received {:graded, _}
      assert ref(root) == h

      name = "staging-#{today()}-1"
      assert git!(root, ["rev-parse", name <> "^{commit}"]) == h
      message = tag(root, name)
      assert message =~ h
      assert message =~ "digest: #{@digest}"
      assert message =~ "landed: shipped"
      assert message =~ "called by: runner"
    end

    @tag scenario: "coding-loop/FR-045/S6"
    test "coding-loop/FR-045/S6 a deploy out of turn skips the quiet window and names its caller",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:waiting, _} = staging_tick(root, @deployed, now: later(10)).staging
      assert ran() == []

      now = later(10)

      assert {:deployed, %{commit: ^h}} =
               Staging.call(root, "orchestrator", now: now, cmd: host(@deployed))

      assert [{["--host", "staging", "--json"], _dir}] = deploys(ran())
      assert_received {:worktree, ^h, []}
      assert ref(root) == h
      message = tag(root, "staging-#{Calendar.strftime(now, "%Y-%m-%d")}-1")
      assert message =~ "called by: orchestrator"
      assert message =~ "digest: #{@digest}"
      assert loop!(root, ["log", "--staging"]) =~ ~r/staging_deployed .*by=orchestrator/
    end

    @tag scenario: "coding-loop/FR-045/S6"
    test "coding-loop/FR-045/S6 the rest of the rule still holds out of turn", %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)

      # not graded green: the head is graded in a scratch worktree, red here
      assert {:waiting, reason} =
               Staging.call(root, "orchestrator",
                 now: later(10),
                 cmd: host(@deployed),
                 grade: grader(false)
               )

      assert reason =~ "prepush"
      graded!(root)

      assert {:waiting, reason} =
               Staging.call(root, "orchestrator",
                 now: later(10),
                 cmd: host(@deployed),
                 grade: grader(false)
               )

      assert reason =~ "prepush failed"
      assert deploys(ran()) == []
      assert ref(root) == nil
    end

    @tag scenario: "coding-loop/FR-045/S7"
    test "coding-loop/FR-045/S7 out of turn under a hold is refused naming the hold",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)
      Staging.pause(root, "person", "someone is testing")

      assert {:waiting, reason} =
               Staging.call(root, "orchestrator", now: later(31), cmd: host(@deployed))

      assert reason =~ "hold staging"
      assert deploys(ran()) == []
      assert ref(root) == nil

      assert_raise Mix.Error, ~r/hold staging/, fn ->
        loop!(root, ["deploy", "--staging", "--by", "orchestrator"])
      end

      assert deploys(ran()) == []
    end

    @tag scenario: "coding-loop/FR-045/S2"
    test "coding-loop/FR-045/S2 a landing inside the quiet window waits for the window",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:waiting, reason} = staging_tick(root, @deployed, now: later(10)).staging
      assert reason =~ "quiet"
      assert deploys(ran()) == []

      assert {:deployed, _} = staging_tick(root, @deployed, now: later(31)).staging
      assert length(deploys(ran())) == 1
    end

    @tag scenario: "coding-loop/FR-045/S3"
    test "coding-loop/FR-045/S3 nothing new since the last deploy deploys nothing", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)
      git!(root, ["update-ref", @ref, h])

      assert {:waiting, _} = staging_tick(root, @deployed).staging
      assert deploys(ran()) == []
    end

    @tag scenario: "coding-loop/FR-045/S4"
    test "coding-loop/FR-045/S4 a head not graded on prepush is graded in a scratch worktree first",
         %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      green!(root, h, "precommit")

      assert {:waiting, reason} = staging_tick(root, @deployed, grade: grader(false)).staging

      assert reason =~ "prepush"
      assert_received {:graded, ^h}
      assert deploys(ran()) == []
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush")["status"] == "failed"

      assert {:waiting, _} = staging_tick(root, @deployed, grade: grader(true)).staging
      refute_received {:graded, _}
    end

    @tag scenario: "coding-loop/FR-045/S4"
    test "coding-loop/FR-045/S4 a green prepush in the scratch worktree deploys and is recorded",
         %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)

      assert {:deployed, _} = staging_tick(root, @deployed, grade: grader(true)).staging

      assert_received {:graded, ^h}
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush")["status"] == "ok"
      assert tag(root, "staging-#{today()}-1") =~ "landed: fixture"
    end

    test "coding-loop/FR-320/S1 a fresh scratch worktree is prepared before prepush grades it",
         %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      scratch = Path.join(Path.dirname(root), "worktrees/staging")
      refute File.exists?(scratch)

      assert {:deployed, %{commit: ^h}} =
               staging_tick(root, [], cmd: fetching(@deployed), grade: mix_gate(dir)).staging

      assert_received {:graded, ^h}
      assert ["deps.get", "compile", "gatehouse.githooks"] = prepared(ran(), scratch)
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush")["status"] == "ok"
    end

    test "coding-loop/FR-320/S2 a failed preparation records no verdict and is retried after a backoff",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 0]")
      h = head(root)
      now = DateTime.utc_now()
      unfetchable = [{["mix", "deps.get"], {"** (Mix) could not reach hex.pm\n", 1}}]

      assert {:waiting, reason} =
               staging_tick(root, unfetchable, now: now, grade: grader(true)).staging

      assert reason =~ "preparing the scratch worktree"
      assert reason =~ "mix deps.get"
      assert reason =~ "could not reach hex.pm"
      refute_received {:graded, _}
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush") == nil
      assert length(for {["mix", "deps.get"], _, _} <- ran(), do: 1) == 1
      assert Staging.held(root) == nil
      assert staging_items(root) == []

      assert {:waiting, reason} =
               staging_tick(root, unfetchable, now: DateTime.add(now, 60), grade: grader(true)).staging

      assert reason =~ "next try"
      assert ran() == []

      assert {:deployed, %{commit: ^h}} =
               staging_tick(root, @deployed, now: DateTime.add(now, 6 * 60), grade: grader(true)).staging

      assert_received {:graded, ^h}
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush")["status"] == "ok"
    end

    test "coding-loop/FR-320/S3 a gate run that ends before any step records no verdict",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 0]")
      h = head(root)
      now = DateTime.add(DateTime.utc_now(), 60)

      assert {:waiting, reason} = staging_tick(root, [], now: now, grade: mix_gate(dir)).staging

      assert_received {:graded, ^h}
      assert reason =~ "before any step"
      assert reason =~ "the dependency is not available"
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush") == nil
      assert deploys(ran()) == []
    end

    @tag scenario: "coding-loop/FR-045/S5"
    test "coding-loop/FR-045/S5 with no staging host nothing deploys", %{dir: dir} do
      root = repo!(dir, %{"draft" => unplanned()})
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert staging_tick(root, @deployed).staging == :off
      assert ran() == []
      assert git!(root, ["tag", "-l", "staging-*"]) == ""
    end

    test "coding-loop/FR-309/S1 the product's command deploys from a clean worktree at the head",
         %{dir: dir} do
      root = product!(dir, ~s([host: "dev", deploy: ["sh", "scripts/staging-deploy.sh"]]))
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:deployed, %{commit: ^h}} = staging_tick(root, []).staging

      runs = ran()
      assert deploys(runs) == []
      assert [{dir, env}] = for({["sh", "scripts/staging-deploy.sh"], d, e} <- runs, do: {d, e})
      assert {"GATEHOUSE_ACTOR", "runner"} in env
      assert git!(dir, ["rev-parse", "HEAD"]) == h
      assert Lagrange.Loop.Git.changed(dir) == []
      assert ref(root) == h
      assert tag(root, "staging-#{today()}-1") =~ "digest: none"
    end

    test "the product command's last line `digest VALUE` names the digest", %{dir: dir} do
      root = product!(dir, ~s([host: "dev", deploy: ["sh", "deploy.sh"]]))
      h = head(root)
      landed!(root, h)
      green!(root, h)

      out = "digest early\nbuilt\ndigest #{@digest}\n"
      assert {:deployed, _} = staging_tick(root, [{["sh", "deploy.sh"], {out, 0}}]).staging
      assert tag(root, "staging-#{today()}-1") =~ "digest: #{@digest}\n"
    end

    test "a second deploy on the same day is tagged 2 and names only its own landings",
         %{dir: dir} do
      root = product!(dir, ~s([host: :staging, smoke: ["true"]]))
      h = head(root)
      landed!(root, h)
      green!(root, h)
      assert {:deployed, _} = staging_tick(root, @deployed).staging

      git!(root, ["commit", "-q", "--allow-empty", "-m", "next landing"])
      n = head(root)
      landed!(root, n, "next")
      green!(root, n)
      assert {:deployed, _} = staging_tick(root, @deployed).staging

      message = tag(root, "staging-#{today()}-2")
      assert message =~ n
      assert message =~ "landed: next"
      refute message =~ "shipped"
      assert message =~ "smoke: true exited 0"
    end

    test "a landing in progress waits", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      loop =
        Ash.create!(
          Lagrange.Loop.Store.Loop,
          %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: h},
          action: :start
        )

      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: "c", kind: "archived", data: %{}},
        action: :record
      )

      assert {:waiting, reason} = staging_tick(root, @deployed).staging
      assert reason =~ "landing"
      assert deploys(ran()) == []
    end

    test "a revert started and not landed waits", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      Ash.create!(Event, %{repo_root: root, change: "c", kind: "revert_started", data: %{}},
        action: :record
      )

      assert {:waiting, reason} = staging_tick(root, @deployed).staging
      assert reason =~ "revert"

      Ash.create!(Event, %{repo_root: root, change: "c", kind: "revert_landed", data: %{}},
        action: :record
      )

      assert {:deployed, _} = staging_tick(root, @deployed).staging
    end

    test "with push: true the ref and the tag reach origin; without it they stay local",
         %{dir: dir} do
      origin = Path.join(dir, "origin.git")
      git!(dir, ["init", "-b", "main", "-q", "--bare", origin])
      root = product!(dir, "[host: :staging]", ", push: true")
      git!(root, ["remote", "add", "origin", origin])
      h = head(root)
      landed!(root, h)
      green!(root, h)

      assert {:deployed, _} = staging_tick(root, @deployed).staging

      assert git!(origin, ["rev-parse", @ref]) == h
      assert git!(origin, ["tag", "-l", "staging-*"]) == "staging-#{today()}-1"

      local = product!(Path.join(dir, "local"), "[host: :staging]")
      git!(local, ["remote", "add", "origin", origin])
      landed!(local, head(local))
      green!(local, head(local))
      assert {:deployed, _} = staging_tick(local, @deployed).staging
      assert git!(origin, ["tag", "-l", "staging-*"]) == "staging-#{today()}-1"
    end
  end

  describe "a failed deploy" do
    @tag scenario: "coding-loop/FR-046/S1"
    test "coding-loop/FR-046/S1 a failed smoke rolls back, holds staging only and asks the orchestrator",
         %{dir: dir} do
      marker = Path.join(dir, "on_wait_ran")

      root =
        product!(
          dir,
          ~s([host: :staging, smoke: ["curl -fs https://staging.example.test/up"]]),
          ", on_wait: \"touch #{marker}\""
        )

      due = DateTime.utc_now() |> DateTime.add(13 * 3600) |> DateTime.to_iso8601()

      {:ok, _} =
        Lagrange.Loop.PlanItems.add(root, "next-window", base: "main", due: due, bridge: "step")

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

    @tag scenario: "coding-loop/FR-046/S2"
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

    @tag scenario: "coding-loop/FR-046/S2"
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

    @tag scenario: "coding-loop/FR-046/S3"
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

    test "coding-loop/FR-309/S2 a failing product command holds staging without rollback",
         %{dir: dir} do
      root = product!(dir, ~s([host: "dev", deploy: ["sh", "scripts/staging-deploy.sh"]]))
      h = head(root)
      landed!(root, h)
      green!(root, h)

      decision =
        staging_tick(root, [{["sh", "scripts/staging-deploy.sh"], {"probe failed\n", 1}}])

      runs = ran()
      assert deploys(runs) == []
      assert rollbacks(runs) == []
      assert {:failed, %{step: "deploy"}} = decision.staging
      assert ref(root) == nil
      assert Staging.held(root) =~ "staging"
      assert [item] = staging_items(root)
      assert item.data["command"] == "sh scripts/staging-deploy.sh"
      assert item.data["output"] =~ "probe failed"
      assert item.data["rollback"] == nil
    end

    @release ~s([host: "dev", release: [row: "app", dir: "_build/prod/rel/app", env: [{"MIX_ENV", "prod"}]]])
    @serve ["sudo", "-n", "/usr/local/sbin/lagrange-serve", "app"]

    defp serves(runs),
      do:
        for(
          {[_, _, _, _, _] = argv, d, _} <- runs,
          List.starts_with?(argv, @serve),
          do: {argv, d}
        )

    defp releasing(root) do
      h = head(root)
      landed!(root, h)
      green!(root, h)
      h
    end

    test "coding-loop/FR-398/S1 the loop builds and installs the release without a product script",
         %{dir: dir} do
      root = product!(dir, @release)
      h = releasing(root)

      assert {:deployed, %{commit: ^h}} = staging_tick(root, []).staging

      runs = ran()
      assert deploys(runs) == []

      assert [{["mix", "release", "--overwrite"], wt, env}] =
               Enum.filter(runs, &match?({["mix", "release" | _], _, _}, &1))

      assert {"MIX_ENV", "prod"} in env
      assert {"GATEHOUSE_ACTOR", "runner"} in env
      assert git!(wt, ["rev-parse", "HEAD"]) == h
      assert [{argv, _}] = serves(runs)
      assert List.last(argv) == Path.join(wt, "_build/prod/rel/app")
      assert ref(root) == h
      assert tag(root, "staging-#{today()}-1") =~ "digest: #{h}
"
    end

    test "coding-loop/FR-398/S2 a custom build argv replaces the default", %{dir: dir} do
      config =
        ~s([host: "dev", release: [row: "app", dir: "rel", build: ["mix", "do", "deps.get", "+", "release"]]])

      root = product!(dir, config)
      releasing(root)

      assert {:deployed, _} = staging_tick(root, []).staging
      runs = ran()
      assert Enum.any?(runs, &match?({["mix", "do", "deps.get", "+", "release"], _, _}, &1))
      refute Enum.any?(runs, &match?({["mix", "release", "--overwrite"], _, _}, &1))
    end

    @tag scenario: "coding-loop/FR-1987/S1"
    test "coding-loop/FR-1987/S1 a host without lagrange-serve skips the release", %{dir: dir} do
      root = product!(dir, @release)
      releasing(root)

      assert :off = staging_tick(root, [], served?: false).staging
      assert ran() == []
      assert Staging.held(root) == nil
      assert ref(root) == nil
    end

    test "coding-loop/FR-399/S1 a failing build never installs", %{dir: dir} do
      root = product!(dir, @release)
      releasing(root)

      assert {:failed, %{step: "build"}} =
               staging_tick(root, [{["mix", "release"], {"compile error\n", 1}}]).staging

      runs = ran()
      assert serves(runs) == []
      assert rollbacks(runs) == []
      assert ref(root) == nil
      assert Staging.held(root) =~ "staging"
      assert [item] = staging_items(root)
      assert item.data["output"] =~ "compile error"
    end

    test "coding-loop/FR-399/S2 a failing install holds without a rollback", %{dir: dir} do
      root = product!(dir, @release)
      releasing(root)

      assert {:failed, %{step: "serve"}} =
               staging_tick(root, [{@serve, {"probe failed\n", 1}}]).staging

      runs = ran()
      assert length(serves(runs)) == 1
      assert rollbacks(runs) == []
      assert deploys(runs) == []
      assert ref(root) == nil
      assert Staging.held(root) =~ "staging"
    end

    test "coding-loop/FR-400/S1 release and deploy together are refused" do
      assert_raise ArgumentError, ~r/release.*deploy|deploy.*release/, fn ->
        Lagrange.Loop.Config.validate(
          staging: [release: [row: "app", dir: "rel"], deploy: ["true"]]
        )
      end
    end

    test "coding-loop/FR-400/S2 a release setting that cannot deploy is refused" do
      for bad <- [
            [row: "app", dir: "../rel"],
            [row: "app", dir: "/abs/rel"],
            [row: "app"],
            [dir: "rel"],
            [row: "App", dir: "rel"],
            [row: "app", dir: "rel", build: []],
            [row: "app", dir: "rel", env: ["MIX_ENV=prod"]]
          ] do
        assert_raise ArgumentError, ~r/release/, fn ->
          Lagrange.Loop.Config.validate(staging: [release: bad])
        end
      end

      assert Lagrange.Loop.Config.validate(staging: [release: [row: "app", dir: "rel"]])[
               :staging
             ][:release][:build] ==
               ["mix", "release", "--overwrite"]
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

  defp direct(root, head, opts) do
    Staging.tick(
      root,
      head,
      Lagrange.Loop.Config.load(root),
      Keyword.merge(
        [now: later(31), cmd: host(@deployed), base: "main", served?: true, profile: nil],
        opts
      )
    )
  end

  defp short_sha(sha), do: String.slice(sha, 0, 12)

  describe "the grade apart from the tick" do
    test "the tick returns while the prepush runs and the tick after it deploys", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      grade = held_grade()

      assert {:waiting, reason} = direct(root, h, grade: grade)
      assert reason == "prepush runs on #{short_sha(h)}"
      assert_receive {:grading, ^h, pid}, 30_000
      assert deploys(ran()) == []
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush") == nil

      send(pid, :release)
      graded!(root)

      assert {:deployed, %{commit: ^h}} = direct(root, h, grade: grade)
      assert Gatehouse.Verdicts.fetch(root, tree(root, h), "prepush")["status"] == "ok"
      assert length(deploys(ran())) == 1
    end

    test "a second tick on one candidate starts no second grade", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      grade = held_grade()

      assert {:waiting, _} = direct(root, h, grade: grade)
      assert_receive {:grading, ^h, pid}, 30_000

      assert {:waiting, reason} = direct(root, h, grade: grade)
      assert reason == "prepush runs on #{short_sha(h)}"
      refute_receive {:grading, _, _}, 200
      assert [{^h, _}] = graders(root)

      send(pid, :release)
      graded!(root)
    end

    test "a newer stable head stops the older candidate's grade", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      old = head(root)
      grade = held_grade()

      assert {:waiting, _} = direct(root, old, grade: grade)
      assert_receive {:grading, ^old, old_pid}, 30_000
      ref = Process.monitor(old_pid)

      git!(root, ["commit", "--allow-empty", "-m", "two"])
      new = head(root)

      assert {:waiting, reason} = direct(root, new, grade: grade)
      assert reason == "prepush runs on #{short_sha(new)}"
      assert_receive {:DOWN, ^ref, :process, _, :killed}, 5_000
      assert_receive {:grading, ^new, new_pid}, 30_000
      assert Staging.grader(root, old) == nil
      assert [{^new, _}] = graders(root)
      assert Gatehouse.Verdicts.fetch(root, tree(root, old), "prepush") == nil

      send(new_pid, :release)
      graded!(root)
    end

    test "a profile naming a verify host runs the prepush there", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      test = self()

      check = fn _dir, gate, _base, opts ->
        send(test, {:checked, gate, opts[:host], opts[:route]})
        %{passed: true, failing: [], findings: []}
      end

      profile = %Lagrange.Loop.HostProfile{verify_host: "gate@check.example"}

      assert {:waiting, _} = direct(root, h, check: check, profile: profile)
      graded!(root)
      assert_receive {:checked, "prepush", "gate@check.example", true}
      assert {:deployed, %{commit: ^h}} = direct(root, h, check: check, profile: profile)
    end

    test "a profile with no verify host runs the prepush locally", %{dir: dir} do
      root = product!(dir, "[host: :staging]")
      h = head(root)
      test = self()

      check = fn _dir, gate, _base, opts ->
        send(test, {:checked, gate, Keyword.has_key?(opts, :host)})
        %{passed: true, failing: [], findings: []}
      end

      assert {:waiting, _} = direct(root, h, check: check, profile: nil)
      graded!(root)
      assert_receive {:checked, "prepush", false}
    end

    test "the reads of one tick do not grow with the live loops", %{dir: dir} do
      root = product!(dir, "[host: :staging, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      handler = "staging-reads-#{System.unique_integer([:positive])}"

      :ok =
        :telemetry.attach(
          handler,
          [:lagrange, :loop, :repo, :query],
          &__MODULE__.count_query/4,
          self()
        )

      on_exit(fn -> :telemetry.detach(handler) end)

      reads = fn live ->
        for n <- 1..live do
          Ash.create!(
            Lagrange.Loop.Store.Loop,
            %{repo_root: root, changes: ["c#{live}-#{n}"], base: "main", kind: "code"},
            action: :start
          )
        end

        queries()
        assert {:waiting, reason} = direct(root, h, now: later(10))
        assert reason =~ "quiet"
        queries()
      end

      one = reads.(1)
      assert one > 0
      assert reads.(4) == one
    end
  end
end
