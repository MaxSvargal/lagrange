defmodule Lagrange.Loop.McpStdoutTest do
  # protects: coding-loop/FR-513 `mix lagrange.loop mcp` writes only protocol
  # frames to stdout: a stale build compiles with its output on stderr, and a
  # current one prints no `==> muontrap` line on either stream.
  use ExUnit.Case, async: true

  @moduletag timeout: 600_000

  @root Path.expand("../../../../..", __DIR__)
  @step_alias Path.join(@root, "packages/gatehouse/priv/mix/step_alias.exs")
  @muontrap Path.join(@root, "packages/vendor/muontrap")
  @env [{"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}]
  @initialize ~s({"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}\n)

  @tag scenario: "coding-loop/FR-513/S1"
  test "a stale build compiles on stderr and stdout holds only frames" do
    dir = project()

    {stdout, stderr} = start(dir)

    assert stdout != ""
    for line <- String.split(stdout, "\n", trim: true), do: assert({:ok, _} = JSON.decode(line))
    assert stderr =~ "Generated fake_loop app"
    refute stdout =~ "==>"
  end

  @tag scenario: "coding-loop/FR-513/S2"
  test "a current build prints nothing before the first frame" do
    dir = project()
    {_stdout, _stderr} = start(dir)

    {stdout, stderr} = start(dir)

    assert String.starts_with?(stdout, ~s({"jsonrpc"))
    refute stdout =~ "==> muontrap"
    refute stderr =~ "==> muontrap"
  end

  # Starts the server as a chat does, with `initialize` on stdin, and answers
  # its stdout and its stderr.
  defp start(dir) do
    File.write!(Path.join(dir, "in.jsonl"), @initialize)

    {stdout, status} =
      System.cmd("sh", ["-c", "mix lagrange.loop mcp < in.jsonl 2> err.txt"], cd: dir, env: @env)

    stderr = File.read!(Path.join(dir, "err.txt"))
    assert status == 0, stderr
    {stdout, stderr}
  end

  # A product with the step alias, the vendored muontrap as a local
  # dependency, and a dependency whose `lagrange.loop mcp` answers one frame.
  defp project do
    dir = Path.join(System.tmp_dir!(), "loop-mcp-stdout-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    loop = Path.join(dir, "fake_loop")
    File.mkdir_p!(Path.join(loop, "lib/mix/tasks"))

    File.write!(Path.join(loop, "mix.exs"), """
    defmodule FakeLoop.MixProject do
      use Mix.Project
      def project, do: [app: :fake_loop, version: "0.1.0", deps: []]
    end
    """)

    File.write!(Path.join(loop, "lib/mix/tasks/lagrange.loop.ex"), """
    defmodule Mix.Tasks.Lagrange.Loop do
      use Mix.Task

      def run(["mcp"]) do
        _ = IO.read(:stdio, :line)
        IO.write(~s({"jsonrpc":"2.0","id":1,"result":{}}\\n))
      end
    end
    """)

    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file(#{inspect(@step_alias)})

    defmodule Scratch.MixProject do
      use Mix.Project

      def project do
        [
          app: :scratch,
          version: "0.1.0",
          deps_path: #{inspect(Path.join(@root, "deps"))},
          lockfile: #{inspect(Path.join(@root, "mix.lock"))},
          aliases: Gatehouse.StepAlias.aliases(),
          deps: [
            {:muontrap, path: #{inspect(@muontrap)}, override: true},
            {:fake_loop, path: "fake_loop"}
          ]
        ]
      end
    end
    """)

    dir
  end
end
