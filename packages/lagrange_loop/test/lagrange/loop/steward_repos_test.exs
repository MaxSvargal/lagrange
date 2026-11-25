defmodule Lagrange.Loop.StewardReposTest do
  # protects: coding-loop/FR-620 one steward run passes each repository its
  # policy names once, in that repository's own checkout, escalates a missing
  # or foreign checkout in that repository's digest, and shares one state.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward.{Digest, HostActions}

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
end
