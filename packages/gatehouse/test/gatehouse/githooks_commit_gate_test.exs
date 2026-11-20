# protects: testing/FR-1344 - an actor's commit is the gate: the shipped
# pre-commit hook runs the precommit steps on the staged tree, records the
# verdict, refuses a red one, reuses a verdict that stands, judges a partly
# staged commit in a shadow worktree, and runs no step for a person.
defmodule Gatehouse.GithooksCommitGateTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @moduletag timeout: 900_000

  defp source(value), do: "defmodule Bad do\n  def bad, do: :#{value}\nend\n"

  # A gated Mix project on a lane whose precommit has one step, `judge`,
  # failing while `lib/bad.ex` holds `:bad` and recording each run in
  # `ran`. The `mix` first on the PATH runs `gatehouse.run` from this
  # build's code and every other task with the real `mix`. The project
  # ignores nothing, so the gate's own `_build/gatehouse/` output is
  # untracked: the working tree differs from the staged tree after the
  # first run, and the shadow it clones `_build` into differs too, which
  # is how a shadow once started a shadow per level.
  defp fixture(root) do
    project = Path.join(root, "project")
    ran = Path.join(root, "ran")
    File.mkdir_p!(project)
    git!(project, ["init", "-q", "-b", "main"])
    :ok = Gatehouse.Githooks.install(project)

    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0"]
    end
    """)

    put!(project, ".formatter.exs", ~s([inputs: ["*.exs", "lib/**/*.ex"]]\n))

    gate = Path.join(root, "gate.exs")

    File.write!(gate, """
    defmodule FixtureGate do
      def steps(:precommit) do
        [
          %Gatehouse.Step{
            name: "judge",
            paths: ["lib/**"],
            fix: {:edit, "lib/bad.ex"},
            run: fn _argv ->
              File.write!(#{inspect(ran)}, File.cwd!() <> "\\n", [:append])
              if File.read!("lib/bad.ex") =~ ":bad",
                do: {:error, "lib/bad.ex:2: returns :bad"},
                else: :ok
            end
          }
        ]
      end

      def steps(_gate), do: []
    end
    """)

    put!(project, ".gatehouse.exs", ~s([base: "main", gates: FixtureGate]\n))

    put!(project, "lib/bad.ex", source(:good))
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    git!(project, ["switch", "-q", "-c", "lane/one"])

    bin = Path.join(root, "bin")
    gates = Path.join(root, "gates")
    paths = Enum.map_join(:code.get_path(), " ", &"-pa '#{&1}'")

    run =
      "Application.ensure_all_started(:mix); Code.require_file(#{inspect(gate)}); " <>
        "Mix.Tasks.Gatehouse.Run.run(System.argv())"

    put!(bin, "mix", """
    #!/bin/sh
    if [ "$1" = gatehouse.run ]; then
      echo "$PWD" >> '#{gates}'
      if [ "$(wc -l < '#{gates}')" -gt 2 ]; then
        echo "gate recursion: a third gatehouse.run in one commit" >&2
        exit 99
      fi
      shift
      exec elixir #{paths} -e '#{run}' -- "$@"
    fi
    exec '#{System.find_executable("mix")}' "$@"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    %{project: project, bin: bin, ran: ran, gates: gates, root: root}
  end

  # Each commit starts at most two gate VMs, the hook's and its shadow's;
  # the stub `mix` refuses a third, so a recursion fails here and stops.
  defp commit(%{project: project, bin: bin, gates: gates, root: root}, actor) do
    File.rm(gates)

    env = [
      {"TMPDIR", root},
      {"GATEHOUSE_IN_HOOK", nil},
      {"GATEHOUSE_COMMIT_SHADOW", nil},
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", actor},
      {"GATEHOUSE_BASE", nil},
      {"GATEHOUSE_LOCAL_ONLY", "1"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil},
      {"MIX_ENV", nil}
    ]

    result =
      System.cmd("git", @author ++ ["commit", "-q", "-m", "Change the fixture"],
        cd: project,
        env: env,
        stderr_to_stdout: true
      )

    refute elem(result, 0) =~ "gate recursion"
    assert Path.wildcard(Path.join(root, "gatehouse-commit-*")) |> length() <= 1
    result
  end

  defp stage(%{project: project}, text) do
    put!(project, "lib/bad.ex", text)
    git!(project, ["add", "lib/bad.ex"])
    String.trim(git!(project, ["write-tree"]))
  end

  defp ran(%{ran: ran}) do
    case File.read(ran) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  defp commits(%{project: project}), do: git!(project, ["rev-list", "--count", "HEAD"])

  @tag subject: "testing/FR-1344/S1"
  test "a red step refuses the commit and records the red verdict", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:bad))

    assert {out, status} = commit(fx, "agent")

    assert status != 0
    assert commits(fx) == "1\n"
    assert out =~ "judge"
    assert out =~ "lib/bad.ex"
    assert out =~ "gatehouse-commit.log"

    assert %{"status" => "failed", "failed" => [%{"step" => "judge"}]} =
             Verdicts.fetch(fx.project, tree, "precommit")
  end

  @tag subject: "testing/FR-1344/S2"
  test "a green commit is made and records an ok verdict on its tree", %{tmp_dir: root} do
    fx = fixture(root)
    _red = stage(fx, source(:bad))
    assert {_, status} = commit(fx, "agent")
    assert status != 0

    stage(fx, source(:fixed))
    assert {out, 0} = commit(fx, "agent")

    assert commits(fx) == "2\n"
    assert length(ran(fx)) == 2
    head = String.trim(git!(fx.project, ["rev-parse", "HEAD^{tree}"]))
    assert %{"status" => "ok"} = Verdicts.fetch(fx.project, head, "precommit"), out
  end

  @tag subject: "testing/FR-1344/S3"
  test "a verdict that stands on the staged tree runs no step", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    :ok = Verdicts.record(fx.project, %{tree: tree, gate: "precommit", status: "ok"})

    assert {out, 0} = commit(fx, "agent")

    assert out =~ "precommit: passed on tree #{String.slice(tree, 0, 12)}"
    assert ran(fx) == []
    assert commits(fx) == "2\n"
  end

  @tag subject: "testing/FR-1344/S3"
  test "a red verdict that stands on the staged tree refuses the commit", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))

    :ok =
      Verdicts.record(fx.project, %{
        tree: tree,
        gate: "precommit",
        status: "failed",
        failed: [%{step: "judge", finding: "lib/bad.ex:2: returns :bad"}]
      })

    assert {out, status} = commit(fx, "agent")

    assert status != 0
    assert out =~ "judge: lib/bad.ex:2"
    assert ran(fx) == []
    assert commits(fx) == "1\n"
  end

  @tag subject: "testing/FR-1344/S4"
  test "an unstaged edit does not reach the verdict", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:fixed))
    put!(fx.project, "lib/bad.ex", source(:bad))

    assert {out, 0} = commit(fx, "agent")

    assert commits(fx) == "2\n"
    assert [dir] = ran(fx)
    refute Path.expand(dir) == Path.expand(fx.project)
    assert out =~ "shadow worktree"
    assert String.trim(git!(fx.project, ["rev-parse", "HEAD^{tree}"])) == tree
    assert %{"status" => "ok"} = Verdicts.fetch(fx.project, tree, "precommit")
    assert File.read!(Path.join(fx.project, "lib/bad.ex")) == source(:bad)
  end

  @tag subject: "testing/FR-1344/S5"
  test "a commit with no actor runs no step", %{tmp_dir: root} do
    fx = fixture(root)
    tree = stage(fx, source(:bad))

    assert {_out, 0} = commit(fx, nil)

    assert commits(fx) == "2\n"
    assert ran(fx) == []
    assert Verdicts.fetch(fx.project, tree, "precommit") == nil
  end
end
