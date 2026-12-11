# protects: testing/FR-2143 - a task `Gatehouse.Gates.in_gate_env/4` re-runs
# in the gate environment leaves its parent holding no build lock while the
# child runs, so a second command in the parent's environment never waits on
# an idle parent (`bound-a-commit-hooks-build-lock-wait`).
defmodule Gatehouse.GatesGateEnvLockTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 600_000

  # A project whose `cli/0` prefers `test` for `precommit`, and a task that
  # runs through `in_gate_env/4`: its child writes its OS pid and holds until
  # `release` exists. The task puts this run's Gatehouse build on its code
  # path, since Mix prunes paths the project does not declare.
  defp fixture(root) do
    project = Path.join(root, "project")
    marker = Path.join(root, "child")
    release = Path.join(root, "release")

    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0"]
      def cli, do: [preferred_envs: [precommit: :test]]
    end
    """)

    put!(project, "lib/mix/tasks/fx.hold.ex", """
    defmodule Mix.Tasks.Fx.Hold do
      use Mix.Task
      def run(args) do
        Code.prepend_path(#{inspect(ebin())})
        gates = Gatehouse.Gates
        gates.in_gate_env("fx.hold", args, fn ->
          File.write!(#{inspect(marker)}, System.pid())
          wait = fn wait ->
            unless File.exists?(#{inspect(release)}), do: (Process.sleep(100); wait.(wait))
          end
          wait.(wait)
        end)
      end
    end
    """)

    %{project: project, marker: marker, release: release}
  end

  defp ebin, do: :gatehouse |> :code.lib_dir() |> to_string() |> Path.join("ebin")

  defp env do
    [
      {"MIX_ENV", nil},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]
  end

  defp await_file(path, ms) do
    deadline = System.monotonic_time(:millisecond) + ms

    Stream.repeatedly(fn -> File.read(path) end)
    |> Enum.find(fn read ->
      match?({:ok, text} when text != "", read) or
        (System.monotonic_time(:millisecond) > deadline and flunk("no #{path}")) or
        (Process.sleep(100) && false)
    end)
  end

  @tag subject: "testing/FR-2143/S1"
  test "the parent of a gate env re-run does not block its own environment",
       %{tmp_dir: root} do
    fx = fixture(root)
    on_exit(fn -> File.write(fx.release, "") end)

    parent =
      Task.async(fn ->
        System.cmd("mix", ["fx.hold"],
          cd: fx.project,
          env: Gatehouse.Tests.ChildEnv.env(env()),
          stderr_to_stdout: true
        )
      end)

    await_file(fx.marker, 240_000)

    second =
      Task.async(fn ->
        System.cmd("mix", ["compile"],
          cd: fx.project,
          env: Gatehouse.Tests.ChildEnv.env(env()),
          stderr_to_stdout: true
        )
      end)

    result = Task.yield(second, 120_000)
    File.write!(fx.release, "")

    assert {:ok, {out, 0}} = result
    refute out =~ "Waiting for lock on the build directory"
    assert {_, 0} = Task.await(parent, 120_000)
  end
end
