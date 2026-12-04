defmodule Lagrange.Loop.StewardReposTest do
  # protects: coding-loop/FR-623 a shadow run covers each repository, fetches
  # nothing, names the main it read and counts one repository's usage for the next.
  # protects: coding-loop/FR-621 the home repository's hold stops a run, another
  # one only its own pass, and staging holds and digests stay per repository.
  # protects: coding-loop/FR-620 one steward run passes each repository its
  # policy names once, in that repository's own checkout, escalates a missing
  # or foreign checkout in that repository's digest and as a result row of the
  # decision log the health pass alerts on, and shares one state, with each
  # repository's rule answers counted against its own daily cap.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.{HealthPass, Inbox, Staging, Steward}
  alias Lagrange.Loop.Steward.{Digest, HostActions, Pause}
  alias Lagrange.Loop.Store.Hold

  @land [
    id: "land-alpha",
    action: :land,
    repo: "alpha",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]
  @deploy [
    id: "deploy-beta",
    action: :deploy,
    repo: "beta",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]
  @gamma [
    id: "deploy-gamma",
    action: :deploy,
    repo: "gamma",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]
  @staging ~s([staging: [deploy: ["sh", "deploy.sh"]]])

  defp head(root, ref \\ "HEAD"), do: git!(root, ["rev-parse", ref])

  # The batch of alpha and the main of beta, both green.
  defp green!(ctx) do
    batch = String.duplicate("a", 40)
    green_row!(ctx, "alpha", "prepush:alpha:r1", batch, %{"branches" => "lane/a"})
    green_row!(ctx, "beta", "prepush:beta:r1", head(ctx.beta))
    ctx
  end

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  # A second checkout of the repository at `root`, under its own name.
  defp second!(ctx, root) do
    second = Path.join([ctx.dir, "second", Path.basename(root)])
    File.mkdir_p!(Path.dirname(second))
    git!(ctx.dir, ["clone", "-q", root, second])
    second
  end

  # `beta`'s checkout cloned from a bare mirror of it, and a commit pushed to
  # the mirror's main after the clone; the commit.
  defp ahead!(ctx) do
    mirror = Path.join([ctx.dir, "mirrors", "beta.git"])
    File.mkdir_p!(Path.dirname(mirror))
    git!(ctx.dir, ["clone", "-q", "--bare", ctx.beta, mirror])
    File.rm_rf!(ctx.beta)
    git!(ctx.dir, ["clone", "-q", mirror, ctx.beta])
    git!(ctx.beta, ["config", "user.email", "loop@example.com"])
    git!(ctx.beta, ["config", "user.name", "Loop"])

    other = Path.join(ctx.dir, "pusher")
    git!(ctx.dir, ["clone", "-q", mirror, other])
    write!(other, "lib/c.ex", "defmodule C do\nend\n")
    git!(other, ["add", "-A"])

    git!(other, ~w(-c user.email=l@example.com -c user.name=L commit -q -m C))
    git!(other, ["push", "-q", "origin", "HEAD:main"])
    head(other)
  end

  # The result lines of one repository in a run's output.
  defp of(run, repo), do: for({^repo, results} <- run, result <- results, do: result)

  defp verbs do
    receive do
      {:steward_root, verb, id, root} -> [{verb, id, root} | verbs()]
    after
      0 -> []
    end
  end

  # A product whose deploy step records where, at what and as whom it ran.
  defp stub_files(out, code \\ 0) do
    %{
      "mix.exs" => """
      defmodule Stub.MixProject do
        use Mix.Project
        def project, do: [app: :stub, version: "0.1.0", deps: []]
      end
      """,
      ".gitignore" => "/_build\n/deps\n",
      "deploy.sh" => """
      { pwd; git rev-parse HEAD; printf '%s\\n' "$GATEHOUSE_ACTOR"; git status --porcelain; } >> "#{out}"
      exit #{code}
      """
    }
  end

  describe "coding-loop/FR-620" do
    @describetag scenario: "coding-loop/FR-620/S1"
    test "each repository's row reaches its verb once, with its own checkout", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land, @deploy]) |> green!()

      assert [{"alpha", alpha}, {"beta", beta}] = steward_run(ctx)
      assert [{"land-alpha|prepush:alpha:r1", "land done"}] = alpha
      assert [{"deploy-beta|prepush:beta:r1", "deploy done"}] = beta

      assert verbs() == [
               {:land, "prepush:alpha:r1", ctx.root},
               {:deploy, "prepush:beta:r1", ctx.beta}
             ]

      assert Enum.map(log_rows(ctx.log), & &1["repo"]) == ~w(alpha alpha beta beta)
    end

    test "the repositories run in the order the policy first names them", %{dir: dir} do
      ctx =
        dir
        |> repos_setup()
        |> policy!([@deploy, @land, Keyword.put(@deploy, :id, "deploy-beta-2")])

      assert [{"beta", _}, {"alpha", _}] = steward_run(ctx)
    end

    test "--checkouts names the directory of the other checkouts", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@deploy]) |> green!()
      elsewhere = Path.join(dir, "elsewhere")
      File.mkdir_p!(elsewhere)
      File.rename!(ctx.beta, Path.join(elsewhere, "beta"))

      assert [{"beta", [{_, "deploy done"}]}] = steward_run(ctx, checkouts: elsewhere)
      assert [{:deploy, _, root}] = verbs()
      assert root == Path.join(elsewhere, "beta")
    end

    test "a policy that does not read is one pass of the home repository", %{dir: dir} do
      ctx = repos_setup(dir)
      assert [{"alpha", [{"policy", {:error, _}}]}] = steward_run(ctx)
      assert [%{"kind" => "policy"}] = Digest.entries(ctx.root, DateTime.utc_now())
    end
  end

  @tag scenario: "coding-loop/FR-620/S2"
  test "the repository's own command deploys in a clean worktree of its checkout", %{dir: dir} do
    out = Path.join(dir, "deployed.txt")
    ctx = dir |> repos_setup(@staging, stub_files(out)) |> policy!([@deploy]) |> green!()
    c = head(ctx.beta)

    assert [{"beta", [{_, "deployed " <> ^c}]}] = steward_run(ctx, actions: HostActions)

    assert [worktree, ^c, "runner"] = out |> File.read!() |> String.split("\n", trim: true)
    assert worktree =~ "beta.loop/staging"
    assert head(ctx.beta, "refs/deploy/staging") == c
    tree = head(ctx.beta, c <> "^{tree}")
    assert %{"status" => "ok", "commit" => ^c} = Gatehouse.Verdicts.fetch(ctx.beta, tree, "serve")
    assert commit(ctx.root, "refs/deploy/staging") == nil
  end

  describe "coding-loop/FR-620/S3" do
    @describetag scenario: "coding-loop/FR-620/S3"

    test "a commit only the mirror holds is fetched and deployed once, main left alone",
         %{dir: dir} do
      out = Path.join(dir, "deployed.txt")
      ctx = dir |> repos_setup(@staging, stub_files(out)) |> policy!([@deploy])
      c = ahead!(ctx)
      main = head(ctx.beta, "main")
      write!(ctx.beta, "lib/app.ex", "defmodule App do\n  # dirty\nend\n")
      green_row!(ctx, "beta", "prepush:beta:r2", c)

      assert [{"beta", [{_, "deployed " <> ^c}]}] = steward_run(ctx, actions: HostActions)
      assert [_, ^c, "runner"] = out |> File.read!() |> String.split("\n", trim: true)
      assert [{"beta", []}] = steward_run(ctx, actions: HostActions)
      assert head(ctx.beta, "main") == main
      assert File.read!(Path.join(ctx.beta, "lib/app.ex")) =~ "dirty"
    end

    test "a fetch that fails is one line and the pass goes on", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@deploy]) |> green!()
      git!(ctx.beta, ["remote", "add", "origin", Path.join(dir, "gone/beta.git")])

      assert [{"beta", [{"fetch:beta", {:error, why}}, {_, "deploy done"}]}] = steward_run(ctx)
      assert why =~ "gone/beta.git"
    end
  end

  describe "coding-loop/FR-621" do
    @tag scenario: "coding-loop/FR-621/S1"
    test "another repository's hold stops only it, named with who placed it", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land, @deploy]) |> green!()
      loop!(second!(ctx, ctx.beta), ~w(pause --steward --by orchestrator --reason looking))

      run = steward_run(ctx)
      assert [{_, "land done"}] = of(run, "alpha")
      assert [{:land, _, _}] = verbs()
      assert [line] = run |> Steward.lines() |> Enum.filter(&String.starts_with?(&1, "beta: "))
      assert line =~ "paused by orchestrator: looking"
    end

    @tag scenario: "coding-loop/FR-621/S2"
    test "the home repository's hold stops the run until it is lifted", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@deploy, @land]) |> green!()
      second = second!(ctx, ctx.root)
      loop!(second, ~w(pause --steward --by person --reason stop))

      run = steward_run(ctx)
      assert verbs() == []
      assert [line] = Steward.lines(run)
      assert line =~ "alpha: " and line =~ "paused by person: stop"
      out = loop!(ctx.root, ["steward", "--policy", ctx.policy, "--log", ctx.log])
      assert out =~ "alpha: paused: the steward is paused by person: stop"

      loop!(second, ~w(resume --steward))
      steward_run(ctx)
      assert [{:deploy, _, _}, {:land, _, _}] = verbs()
    end

    test "a hold of no repository stops the run", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@deploy, @land]) |> green!()

      Ash.create!(
        Hold,
        %{target: "steward", reason: "all", by: "person", lifts: "resume --steward"},
        action: :place
      )

      assert [{_, [{"paused", _}]}] = steward_run(ctx)
      assert verbs() == []
    end

    test "a home hold placed during a run stops the passes after it", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land, @deploy]) |> green!()

      land = fn _ ->
        Pause.pause(ctx.root, "person", "enough")
        {:ok, %{command: "land", result: "landed"}}
      end

      run = steward_run(ctx, replies: [land: land])
      assert [{:land, _, _}] = verbs()
      assert [{"paused", text}] = of(run, "beta")
      assert text =~ "enough"
    end

    @tag scenario: "coding-loop/FR-621/S3"
    test "a failed deploy holds its own repository's staging", %{dir: dir} do
      {a, b} = {Path.join(dir, "a.txt"), Path.join(dir, "b.txt")}
      alpha = Keyword.merge(@deploy, id: "deploy-alpha", repo: "alpha")

      ctx =
        dir
        |> repos_setup(@staging, stub_files(b, 1), {@staging, stub_files(a)})
        |> policy!([alpha, @deploy])

      c = head(ctx.root)
      d = head(ctx.beta)
      green_row!(ctx, "alpha", "prepush:alpha:r1", c)
      green_row!(ctx, "beta", "prepush:beta:r1", d)

      run = steward_run(ctx, actions: HostActions)
      assert [{_, "deployed " <> ^c}] = of(run, "alpha")
      assert [{_, {:error, _}}] = of(run, "beta")
      assert head(ctx.root, "refs/deploy/staging") == c
      assert commit(ctx.beta, "refs/deploy/staging") == nil
      assert Staging.held(ctx.beta) =~ String.slice(d, 0, 12)
      assert Staging.held(ctx.root) == nil
      assert [item] = Enum.filter(Inbox.items(ctx.beta), &(&1.kind == "staging"))
      assert item.reason =~ String.slice(d, 0, 12)

      git!(ctx.beta, ~w(commit --allow-empty -q -m later))
      green_row!(ctx, "beta", "prepush:beta:r2", head(ctx.beta))
      steward_run(ctx, actions: HostActions)
      assert [_, ^d, "runner"] = b |> File.read!() |> String.split("\n", trim: true)
      assert commit(ctx.beta, "refs/deploy/staging") == nil
    end

    @tag scenario: "coding-loop/FR-621/S4"
    test "an escalation goes to its repository's digest", %{dir: dir} do
      entry = Keyword.put(@deploy, :trigger, row: "verdict", gate: "prepush")
      ctx = dir |> repos_setup() |> policy!([entry])
      green_row!(ctx, "beta", "prepush:beta:r9", head(ctx.beta), %{"status" => "red"})

      assert [{"beta", [{_, {:escalated, _}}]}] = steward_run(ctx)
      assert verbs() == []

      listed = loop!(second!(ctx, ctx.beta), ["inbox"])
      assert listed |> String.split("prepush:beta:r9 is not one") |> length() == 2
      refute loop!(ctx.root, ["inbox"]) =~ "steward"
    end
  end

  describe "coding-loop/FR-623" do
    setup %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land, @deploy])
      c = ahead!(ctx)
      {:ok, ctx |> green!() |> Map.put(:c, c)}
    end

    # Every ref of both checkouts, the state and the stream, as bytes.
    defp bytes(ctx) do
      refs =
        for root <- [ctx.root, ctx.beta],
            do:
              {git!(root, ["for-each-ref"]), File.read(Path.join(root, ".git/FETCH_HEAD")),
               head(root)}

      {refs, File.read(ctx.state), File.read(ctx.stream <> ".steward"), File.read(ctx.stream)}
    end

    defp dry_run(ctx),
      do: loop!(ctx.root, ["steward", "--dry-run", "--policy", ctx.policy, "--log", ctx.log])

    @tag scenario: "coding-loop/FR-623/S1"
    test "each repository's records name it and the main it read, nothing moved", ctx do
      before = bytes(ctx)
      out = dry_run(ctx)
      assert bytes(ctx) == before

      lines = String.split(out, "\n")
      assert [land] = Enum.filter(lines, &(&1 =~ "would land"))
      assert land =~ "shadow land-alpha on prepush:alpha:r1: would land"
      assert land =~ "repository alpha, main #{head(ctx.root, "main")}"
      assert [deploy] = Enum.filter(lines, &(&1 =~ "would deploy"))
      assert deploy =~ "shadow deploy-beta on prepush:beta:r1: would deploy"
      assert deploy =~ "repository beta, main #{head(ctx.beta, "origin/main")}"
      assert head(ctx.beta, "origin/main") != ctx.c
      assert out =~ "shadow pass: 2 would act, 0 would escalate"
      assert Enum.map(log_rows(ctx.log), & &1["repo"]) == ~w(alpha beta)
    end

    @tag scenario: "coding-loop/FR-623/S2"
    test "a held repository's shadow names its hold first and still decides", ctx do
      Pause.pause(ctx.beta, "person", "looking")
      run = steward_run(ctx, shadow: true)

      assert [{_, {:shadow, %{outcome: "would land"}}}] = of(run, "alpha")

      assert [{"paused", {:shadow, held}}, {_, {:shadow, %{outcome: "would deploy"}}}] =
               of(run, "beta")

      assert held.outcome =~ "paused by person: looking" and held.repo == "beta"
      assert Pause.held(ctx.beta) =~ "person"
      assert verbs() == []
    end

    test "the home repository's hold is named and every repository decided", ctx do
      Pause.pause(ctx.root, "person", "stop")
      run = steward_run(ctx, shadow: true)

      assert [{"paused", _}, {_, {:shadow, %{outcome: "would land"}}}] = of(run, "alpha")
      assert [{"paused", _}, {_, {:shadow, %{outcome: "would deploy"}}}] = of(run, "beta")
    end

    test "one repository's model usage counts for the shadows after it", ctx do
      entries =
        for repo <- ~w(alpha beta) do
          row!(ctx, %{"row" => "ask", "id" => "ask:" <> repo, "run" => "r", "repo" => repo})

          [
            id: "answer-" <> repo,
            action: :answer,
            repo: repo,
            trigger: [row: "ask"],
            limits: [options: ["continue"]]
          ]
        end

      policy!(ctx, entries, turns_per_day: 1)
      replies = [choose: {:ok, "continue", %{turns: 1, tokens: 10}}]
      run = steward_run(ctx, shadow: true, replies: replies)

      assert [{_, {:shadow, %{outcome: ~s(would answer "continue")}}}] = of(run, "alpha")
      assert [{"cap", {:shadow, cap}}] = of(run, "beta")
      assert cap.outcome == "would stop at its cap"
      refute File.exists?(ctx.state)
    end

    test "a repository with no checkout is a record and no digest entry", ctx do
      policy!(ctx, [@gamma])
      assert [{"gamma", [{"checkout", {:shadow, record}}]}] = steward_run(ctx, shadow: true)
      assert record.outcome == "would escalate (checkout)" and record.repo == "gamma"
      assert Digest.entries_of("gamma", DateTime.utc_now()) == []
    end
  end

  describe "coding-loop/FR-620/S4" do
    @describetag scenario: "coding-loop/FR-620/S4"

    setup %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@gamma, @land, @deploy]) |> green!()
      green_row!(ctx, "gamma", "prepush:gamma:r1", head(ctx.beta))
      {:ok, Map.put(ctx, :gamma, Path.join(ctx.checkouts, "gamma"))}
    end

    defp gamma!(ctx) do
      run = steward_run(ctx)

      assert [{:land, _, alpha}, {:deploy, "prepush:beta:r1", beta}] = verbs()
      assert alpha == ctx.root and beta == ctx.beta
      assert [{_, {:escalated, text}}] = of(run, "gamma")
      # A second run the same day lists nothing more.
      steward_run(ctx)
      refute Enum.any?(verbs(), fn {_, id, _} -> id == "prepush:gamma:r1" end)

      assert [%{"text" => ^text}] =
               Digest.entries(Path.join(ctx.dir, "none/gamma"), DateTime.utc_now())

      assert Digest.entries(ctx.root, DateTime.utc_now()) == []
      assert Digest.entries(ctx.beta, DateTime.utc_now()) == []
      text
    end

    test "no directory: one escalation naming the path", ctx do
      assert gamma!(ctx) =~ ctx.gamma
    end

    test "a clone of another repository: one escalation naming it", ctx do
      git!(ctx.checkouts, ["clone", "-q", ctx.beta, ctx.gamma])
      text = gamma!(ctx)
      assert text =~ ctx.gamma and text =~ "beta"
    end

    test "a worktree of another repository: one escalation naming it", ctx do
      git!(ctx.beta, ["worktree", "add", "-q", "--detach", ctx.gamma])
      text = gamma!(ctx)
      assert text =~ ctx.gamma and text =~ "beta"
    end

    test "a directory that is no checkout: one escalation naming the path", ctx do
      File.mkdir_p!(ctx.gamma)
      assert gamma!(ctx) =~ ctx.gamma
    end
  end

  @tag scenario: "coding-loop/FR-620/S5"
  test "a cap one repository's pass reaches stops the next one's", %{dir: dir} do
    answer = fn repo ->
      [
        id: "answer-" <> repo,
        action: :answer,
        repo: repo,
        trigger: [row: "ask"],
        limits: [options: ["continue", "split"]]
      ]
    end

    ctx =
      dir |> repos_setup() |> policy!([answer.("alpha"), answer.("beta")], turns_per_day: 1)

    for repo <- ~w(alpha beta),
        do:
          row!(ctx, %{
            "row" => "ask",
            "id" => "ask:" <> repo,
            "run" => "run-" <> repo,
            "repo" => repo
          })

    replies = [choose: {:ok, "continue", %{turns: 1, tokens: 10}}]
    run = steward_run(ctx, replies: replies)

    assert [{"answer-alpha|ask:alpha", _}] = of(run, "alpha")
    assert [{"cap", {:escalated, _}}] = of(run, "beta")
    assert [{:choose, "ask:alpha", _}, {{:answer, _}, "ask:alpha", _}] = verbs()

    assert [%{"text" => text}] = Digest.entries(ctx.beta, DateTime.utc_now())
    assert text =~ "stopped at its cap of 1 turns" and text =~ "until 00:00 UTC"
  end

  describe "a repository of the policy with no checkout" do
    setup %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land, @gamma]) |> green!()
      green_row!(ctx, "gamma", "prepush:gamma:r1", head(ctx.beta))
      {:ok, ctx}
    end

    defp checkout_rows(ctx),
      do: for(r <- log_rows(ctx.log), r["what"] =~ "checkout:", do: {r["repo"], r["what"]})

    defp health(ctx),
      do: for(f <- HealthPass.findings(log: ctx.log, units: nil), do: f.key)

    test "is a result row of its own in the decision log, once, and a health alert until it is back",
         ctx do
      steward_run(ctx)
      steward_run(ctx)

      assert [{"gamma", "result checkout: failed: " <> why}] = checkout_rows(ctx)
      assert why =~ "the steward passes no row of gamma: there is no checkout at "
      assert "steward:checkout:gamma" in health(ctx)

      checkout!(ctx.dir, ctx.checkouts, "gamma", "[]", %{})
      run = steward_run(ctx)

      assert [{"deploy-gamma|prepush:gamma:r1", _}] = of(run, "gamma")
      assert [_, {"gamma", "result checkout: ok: " <> _}] = checkout_rows(ctx)
      refute "steward:checkout:gamma" in health(ctx)

      steward_run(ctx)
      assert length(checkout_rows(ctx)) == 2
    end
  end

  test "each repository's rule answers count against its own daily cap", %{dir: dir} do
    rule = fn repo ->
      [
        id: "conflicts-" <> repo,
        action: :answer,
        repo: repo,
        trigger: [row: "ask"],
        limits: [rule: "base_conflict"]
      ]
    end

    ctx = dir |> repos_setup() |> policy!([rule.("alpha"), rule.("beta")], answers_per_day: 1)

    ask = fn repo, id ->
      row!(ctx, %{
        "row" => "ask",
        "id" => id,
        "run" => "run-" <> id,
        "repo" => repo,
        "ask" =>
          "the base origin/main moved and conflicts with branch loop/c/1 in: lib/a.ex; " <>
            "merge origin/main into the branch resolving these paths, then answer"
      })
    end

    ask.("alpha", "ask:a1")
    ask.("alpha", "ask:a2")
    ask.("beta", "ask:b1")

    steward_run(ctx)
    assert verbs() == []

    steward_run(ctx)
    answered = for {{:answer, _}, id, _} <- verbs(), do: id
    assert answered == ["ask:a1", "ask:b1"]

    budget = for e <- Digest.entries(ctx.root, DateTime.utc_now()), e["kind"] == "budget", do: e
    assert [%{"text" => text}] = budget
    assert text =~ "rule answers of alpha at its cap of 1"
    refute Enum.any?(Digest.entries(ctx.beta, DateTime.utc_now()), &(&1["kind"] == "budget"))
  end
end
