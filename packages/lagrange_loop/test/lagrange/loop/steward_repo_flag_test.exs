defmodule Lagrange.Loop.StewardRepoFlagTest do
  # protects: coding-loop/FR-622 a person holds, lifts and reads the steward's
  # pass and the staging of one repository by its name from another checkout,
  # and a staging form that finds no checkout of it changes nothing;
  # coding-loop/FR-12441 `steward --units` reads the killed lanes of the health probe;
  # coding-loop/FR-12474 `steward --land --repo` lands one repository and passes nothing.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Staging
  alias Lagrange.Loop.Steward.{HostActions, Pause}
  alias Lagrange.Loop.Store.Event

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
  @staging ~s([staging: [deploy: ["sh", "deploy.sh"]]])

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  # What each verb was called on, in order.
  defp verbs do
    receive do
      {:steward_root, verb, id, _root} -> [{verb, id} | verbs()]
    after
      0 -> []
    end
  end

  defp profile!(dir, body) do
    path = Path.join(dir, "host/loop_host.exs")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => path})
    path
  end

  # `beta`'s deploy fails until the host has the file `fixed`: its staging hold is set.
  defp held_staging!(dir) do
    files = %{
      "mix.exs" => """
      defmodule Stub.MixProject do
        use Mix.Project
        def project, do: [app: :stub, version: "0.1.0", deps: []]
      end
      """,
      ".gitignore" => "/_build\n/deps\n",
      "deploy.sh" => ~s(test -e "#{Path.join(dir, "fixed")}"\n)
    }

    ctx = dir |> repos_setup(@staging, files) |> policy!([@deploy])
    green_row!(ctx, "beta", "prepush:beta:r1", head(ctx.beta))
    assert [{"beta", [{_, {:error, _}}]}] = steward_run(ctx, actions: HostActions)
    assert Staging.held(ctx.beta)
    ctx
  end

  defp events, do: Event |> Ash.read!() |> Enum.map(& &1.kind) |> Enum.frequencies()

  @tag scenario: "coding-loop/FR-622/S1"
  test "pause and resume --steward --repo hold and lift another repository's pass", %{dir: dir} do
    ctx = dir |> repos_setup() |> policy!([@land, @deploy])
    green_row!(ctx, "alpha", "prepush:alpha:r1", head(ctx.root), %{"branches" => "lane/a"})
    green_row!(ctx, "beta", "prepush:beta:r1", head(ctx.beta))

    out =
      loop!(ctx.root, ~w(pause --steward --repo beta --by orchestrator --reason looking))

    assert out =~ "beta"
    assert Pause.held(ctx.root) == nil
    assert Pause.held(ctx.beta) =~ "paused by orchestrator: looking"
    steward_run(ctx)
    assert verbs() == [{:land, "prepush:alpha:r1"}]

    assert loop!(ctx.root, ~w(resume --steward --repo beta)) =~ "lifted 1 steward hold(s) of beta"
    steward_run(ctx)
    assert verbs() == [{:deploy, "prepush:beta:r1"}]
  end

  @tag scenario: "coding-loop/FR-622/S2"
  test "resume --staging --repo lifts the hold of the steward's checkout", %{dir: dir} do
    ctx = held_staging!(dir)
    profile!(dir, "[steward: [checkouts: #{inspect(ctx.checkouts)}]]")
    File.write!(Path.join(dir, "fixed"), "")
    git!(ctx.beta, ~w(commit --allow-empty -q -m later))
    c = head(ctx.beta)
    green_row!(ctx, "beta", "prepush:beta:r2", c)

    out = loop!(ctx.root, ~w(resume --staging --repo beta --by orchestrator))
    assert out =~ "lifted 1 staging hold(s) of beta"
    assert Staging.held(ctx.beta) == nil

    log = loop!(ctx.root, ~w(log --staging --repo beta))
    assert log =~ ~r/staging_resumed by=orchestrator lifted=1/
    refute loop!(ctx.root, ~w(log --staging)) =~ "staging_resumed"

    assert [{"beta", results}] = steward_run(ctx, actions: HostActions)
    assert Enum.any?(results, &match?({"deploy-beta|prepush:beta:r2", "deployed " <> ^c}, &1))

    loop!(ctx.root, ~w(pause --staging --repo beta --by orchestrator --reason again))
    assert Staging.held(ctx.beta) =~ "set by orchestrator: again"
    assert Staging.held(ctx.root) == nil
  end

  @tag scenario: "coding-loop/FR-12441/S2"
  @tag subject: "coding-loop/FR-12441/S2/a-kill-the-health-probe-lists"
  test "steward --units answers a kill the health probe lists", %{dir: dir} do
    ctx = dir |> repos_setup() |> policy!([@land])
    for name <- ~w(lanes units), do: File.mkdir_p!(Path.join(dir, name))
    profile!(dir, "[lane_reports: #{inspect(Path.join(dir, "lanes"))}]")
    report = Path.join(dir, "lanes/a.report")
    File.write!(report, "work\n")
    kill = "lane-a.service 1798603822 Failed with result 'oom-kill'.\n"
    File.write!(Path.join(dir, "units/lanes-dev1.txt"), kill)
    units = ["--units", Path.join(dir, "units")]

    loop!(ctx.root, ["steward", "--policy", ctx.policy, "--log", ctx.log | units])

    assert [_, "a-RELAUNCHED killed 1798603822", "a-FAILED-SEEN killed 1798603822: " <> why] =
             report |> File.read!() |> String.split("\n", trim: true)

    assert why =~ "a.launch names no launch"
  end

  # `beta` with an origin that already holds the lane one's report hands back.
  defp handed_back!(dir) do
    ctx = dir |> repos_setup() |> policy!([@land, @deploy])
    File.mkdir_p!(Path.join(dir, "lanes"))
    profile!(dir, "[lane_reports: #{inspect(Path.join(dir, "lanes"))}]")
    origin = Path.join(dir, "beta.git")
    git!(dir, ["clone", "-q", "--bare", ctx.beta, origin])
    git!(ctx.beta, ["remote", "add", "origin", origin])
    git!(ctx.beta, ~w(push -q origin main main:lane/one))
    git!(ctx.beta, ~w(fetch -q origin))
    report = Path.join(dir, "lanes/one.report")
    File.write!(report, "one-DONE #{head(ctx.beta)}\n")
    Map.put(ctx, :report, report)
  end

  defp steward!(ctx, args),
    do: loop!(ctx.root, ["steward", "--policy", ctx.policy, "--log", ctx.log | args])

  @tag scenario: "coding-loop/FR-12474/S4"
  test "steward --land lands the repository it names, --no-land lands none", %{dir: dir} do
    ctx = handed_back!(dir)
    handed = File.read!(ctx.report)

    steward!(ctx, ["--no-land"])
    assert File.read!(ctx.report) == handed
    passes = events()["steward_pass"]

    assert steward!(ctx, ~w(--land --repo alpha)) == ""
    assert File.read!(ctx.report) == handed

    assert steward!(ctx, ~w(--land --repo beta)) =~ "beta: one: one-LANDED"
    assert File.read!(ctx.report) =~ "one-LANDED #{head(ctx.beta)}"
    assert events()["steward_pass"] == passes
  end

  @tag scenario: "coding-loop/FR-12474/S5"
  test "steward --land lands nothing in a repository that is held or not in the policy",
       %{dir: dir} do
    ctx = handed_back!(dir)
    handed = File.read!(ctx.report)

    loop!(ctx.root, ~w(pause --steward --repo beta --by orchestrator --reason looking))
    assert steward!(ctx, ~w(--land --repo beta)) =~ "paused by orchestrator: looking"
    loop!(ctx.root, ~w(resume --steward --repo beta))

    policy!(ctx, [@land])
    assert steward!(ctx, ~w(--land --repo beta)) =~ "names no entry of beta"
    assert File.read!(ctx.report) == handed
    assert_raise Mix.Error, ~r/--dry-run/, fn -> steward!(ctx, ~w(--land --dry-run)) end
  end

  describe "coding-loop/FR-622/S3" do
    @describetag scenario: "coding-loop/FR-622/S3"

    test "a profile with no checkouts refuses each staging form and changes nothing",
         %{dir: dir} do
      ctx = held_staging!(dir)
      profile!(dir, "[steward: [every_minutes: 5]]")
      held = Staging.held(ctx.beta)
      before = events()

      for args <- [
            ~w(resume --staging --repo beta),
            ~w(pause --staging --repo beta),
            ~w(log --staging --repo beta)
          ] do
        error = assert_raise Mix.Error, fn -> loop!(ctx.root, args) end
        assert error.message =~ "steward: [checkouts:"
      end

      assert Staging.held(ctx.beta) == held
      assert events() == before
    end

    test "a directory with no checkout of it, or another's, refuses", %{dir: dir} do
      ctx = held_staging!(dir)
      profile!(dir, "[steward: [checkouts: #{inspect(ctx.checkouts)}]]")
      git!(dir, ["clone", "-q", ctx.beta, Path.join(ctx.checkouts, "delta")])
      before = events()

      for {repo, found} <- [{"gamma", "no checkout"}, {"delta", "a checkout of beta"}] do
        error =
          assert_raise Mix.Error, fn ->
            loop!(ctx.root, ["resume", "--staging", "--repo", repo])
          end

        assert error.message =~ found and error.message =~ Path.join(ctx.checkouts, repo)
      end

      assert Staging.held(ctx.beta)
      assert events() == before
    end

    test "--repo without --steward or --staging refuses and holds nothing", %{dir: dir} do
      ctx = repos_setup(dir)
      before = events()

      for args <- [~w(pause --repo beta), ~w(resume --repo beta), ~w(log --repo beta)],
          do: assert_raise(Mix.Error, ~r/--repo goes with/, fn -> loop!(ctx.root, args) end)

      assert Ash.read!(Lagrange.Loop.Store.Hold) == []
      assert events() == before
    end
  end
end
