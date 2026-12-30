defmodule Gatehouse.Tests.CommitGateFixture do
  @moduledoc """
  The gated Mix project and the commit helpers of the commit gate's parts
  (`testing/FR-1344`, `testing/FR-1365`).
  """

  import ExUnit.Assertions
  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @meta "openspec/changes/c/.openspec.yaml"
  @metadata Path.expand(
              "../../../gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex",
              __DIR__
            )

  def source(value), do: "defmodule Bad do\n  def bad, do: :#{value}\nend\n"

  # A gated Mix project on a lane whose precommit has one step, `judge`,
  # failing while `lib/bad.ex` holds `:bad` and recording each run in
  # `ran` and the environment of its commands in `step.env`; while it holds
  # `:hang` the step writes its VM's OS pid to `vm` and blocks, for a test
  # that kills the gate VM mid-run. The `mix` first on the PATH runs `gatehouse.run` from this build's
  # code and every other task with the real `mix`. The project ignores nothing, so the gate's own
  # `_build/gatehouse/` output is untracked: the working tree differs from the staged tree after the
  # first run, and the shadow it clones `_build` into differs too, which
  # is how a shadow once started a shadow per level. With `loop_state: true`
  # the base also holds the open change `c` and a step `mark`, of no
  # paths, appends to `marker` on each run, and the gate reads metadata
  # through the dialect (`coding-loop/FR-791`).
  def fixture(root, opts \\ []) do
    project = Path.join(root, "project")
    ran = Path.join(root, "ran")
    marker = Path.join(root, "marker")
    loop_state? = Keyword.get(opts, :loop_state, false)
    deps_own? = Keyword.get(opts, :deps_own, false)
    vm = Path.join(root, "vm.pid")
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
              File.write!(#{inspect(step_env(root))}, elem(System.cmd("env", []), 0))

              if File.read!("lib/bad.ex") =~ ":hang" do
                File.write!(#{inspect(vm)} <> ".part", :os.getpid())
                File.rename!(#{inspect(vm)} <> ".part", #{inspect(vm)})
                Process.sleep(:infinity)
              end

              if File.read!("lib/bad.ex") =~ ":bad",
                do: {:error, "lib/bad.ex:2: returns :bad"},
                else: :ok
            end
          }
        ] ++
          #{if deps_own?, do: "[%Gatehouse.Step{name: \"deps_own\", fix: {:edit, \"deps\"}, run: fn _argv -> Gatehouse.DepsOwn.main(File.cwd!()) end}]", else: "[]"} ++
          #{if loop_state?, do: mark(marker), else: "[]"}
      end

      def steps(_gate), do: []
    end
    """)

    put!(project, ".gatehouse.exs", ~s([base: "main", gates: FixtureGate]\n))

    if loop_state?, do: put!(project, @meta, meta(1))
    put!(project, "lib/bad.ex", source(:good))
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    git!(project, ["switch", "-q", "-c", "lane/one"])

    bin = Path.join(root, "bin")
    gates = Path.join(root, "gates")
    paths = Gatehouse.GitFixture.pa_args()

    run =
      "Application.ensure_all_started(:mix); Code.require_file(#{inspect(gate)}); " <>
        dialect(loop_state?) <>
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
    %{project: project, bin: bin, ran: ran, gates: gates, root: root, vm: vm, marker: marker}
  end

  def meta_path, do: @meta

  def meta(priority, status \\ "approved"),
    do: "schema: lagrange\ncreated: 2026-11-23\nstatus: #{status}\npriority: #{priority}\n"

  defp mark(marker) do
    """
    [
      %Gatehouse.Step{
        name: "mark",
        fix: {:edit, "x"},
        run: fn _argv -> File.write!(#{inspect(marker)}, "ran\\n", [:append]) end
      }
    ]
    """
  end

  defp dialect(false), do: ""

  defp dialect(true),
    do:
      "Code.ensure_loaded?(Gatehouse.OpenSpec.Metadata) or " <>
        "Code.require_file(#{inspect(@metadata)}); "

  # Each commit starts at most two gate VMs, the hook's and its shadow's;
  # the stub `mix` refuses a third, so a recursion fails here and stops.
  def commit(%{project: project, bin: bin, gates: gates, root: root}, actor) do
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

  def stage(%{project: project}, text) do
    put!(project, "lib/bad.ex", text)
    git!(project, ["add", "lib/bad.ex"])
    String.trim(git!(project, ["write-tree"]))
  end

  # The `GIT_` variables a command of the step `judge` saw in its last run.
  def step_git_env(%{root: root}) do
    for line <- root |> step_env() |> File.read!() |> String.split("\n"),
        String.starts_with?(line, "GIT_"),
        do: line |> String.split("=") |> hd()
  end

  defp step_env(root), do: Path.join(root, "step.env")

  def ran(%{ran: ran}) do
    case File.read(ran) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  def commits(%{project: project}), do: git!(project, ["rev-list", "--count", "HEAD"])
end
