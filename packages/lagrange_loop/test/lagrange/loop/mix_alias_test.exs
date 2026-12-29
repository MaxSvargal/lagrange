unless Code.ensure_loaded?(Lagrange.Loop.MixAlias),
  do: Code.require_file("../../../priv/mix/loop_alias.exs", __DIR__)

defmodule Lagrange.Loop.MixAliasTest do
  # protects: coding-loop/FR-509 a read-only loop command on a current build
  # takes no build lock: the alias knows the read-only commands and finds a
  # path dependency stale only when a source is not older than its manifest.
  # protects: coding-loop/FR-10458 a focused run loads the build in place and compiles nothing.
  # guards: the focus case builds a scratch Mix project; no ladder rung builds and runs a project.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.MixAlias

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "the read-only commands are the reading ones" do
    for args <- [["status"], ["status", "--json"], ["inbox"], ["log", "ab12"], ["sessions"]],
        do: assert(MixAlias.read_only?(args), inspect(args))

    for args <- [["run", "c"], ["watch"], ["sessions", "add", "x"], ["stop"], []],
        do: refute(MixAlias.read_only?(args), inspect(args))
  end

  test "a path dependency is stale with no manifest or a source not older than it", %{
    tmp_dir: dir
  } do
    dep = Path.join(dir, "dep")
    build = Path.join(dir, "_build")
    manifest = Path.join([build, "lib", "dep", ".mix", "compile.elixir"])
    File.mkdir_p!(Path.join(dep, "lib"))
    File.write!(Path.join(dep, "lib/a.ex"), "a")
    File.write!(Path.join(dep, "mix.exs"), "m")

    assert MixAlias.stale([dep: dep], build) == [:dep]

    old = System.os_time(:second) - 100

    for path <- [
          dep,
          Path.join(dep, "lib"),
          Path.join(dep, "lib/a.ex"),
          Path.join(dep, "mix.exs")
        ],
        do: File.touch!(path, old)

    File.mkdir_p!(Path.dirname(manifest))
    File.write!(manifest, "")
    File.touch!(manifest, old + 10)
    assert MixAlias.stale([dep: dep], build) == []

    File.touch!(Path.join(dep, "lib/a.ex"), old + 10)
    assert MixAlias.stale([dep: dep], build) == [:dep]
  end

  @alias_file Path.expand("../../../priv/mix/loop_alias.exs", __DIR__)

  @tag scenario: "coding-loop/FR-10458/S2"
  @tag timeout: 300_000
  test "a focused run on a built checkout compiles nothing", %{tmp_dir: dir} do
    dep = Path.join(dir, "focus_dep")
    File.mkdir_p!(Path.join(dep, "lib"))

    File.write!(Path.join(dep, "mix.exs"), """
    defmodule FocusDep.MixProject do
      use Mix.Project
      def project, do: [app: :focus_dep, version: "0.1.0"]
    end
    """)

    File.write!(Path.join(dep, "lib/focus.ex"), """
    defmodule Mix.Tasks.Lagrange.Focus do
      use Mix.Task
      def run(args), do: IO.puts("focus ran " <> Enum.join(args, " "))
    end
    """)

    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file(#{inspect(@alias_file)})

    defmodule Scratch.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :scratch,
          version: "0.1.0",
          deps: [{:focus_dep, path: "focus_dep"}],
          aliases: Lagrange.Loop.MixAlias.aliases()
        ]
    end
    """)

    assert {out, 0} = focus(dir)
    assert out =~ "focus ran test/a_test.exs"

    File.write!(Path.join(dep, "lib/other.ex"), "defmodule FocusDep.Other, do: nil\n")
    before = mtimes(dir)

    assert {out, 0} = focus(dir)
    assert out =~ "focus ran test/a_test.exs"
    refute out =~ "Compiling"
    assert mtimes(dir) == before
  end

  # guards: coding-loop/FR-509 a run unit's stop step `reap`, and `help`, run on the build as
  # it is, stale or not, while another process holds the build lock.
  @tag timeout: 300_000
  test "reap and help run under a held build lock over a stale path dependency", %{tmp_dir: dir} do
    dep = Path.join(dir, "loop_dep")
    File.mkdir_p!(Path.join(dep, "lib"))

    File.write!(Path.join(dep, "mix.exs"), """
    defmodule LoopDep.MixProject do
      use Mix.Project
      def project, do: [app: :loop_dep, version: "0.1.0"]
    end
    """)

    File.write!(Path.join(dep, "lib/loop.ex"), """
    defmodule Mix.Tasks.Lagrange.Loop do
      use Mix.Task
      def run(args), do: IO.puts("loop ran " <> Enum.join(args, " "))
    end
    """)

    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file(#{inspect(@alias_file)})

    defmodule Scratch.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :scratch,
          version: "0.1.0",
          deps: [{:loop_dep, path: "loop_dep"}],
          aliases: Lagrange.Loop.MixAlias.aliases()
        ]
    end
    """)

    assert {_, 0} = mix(dir, ["compile"])
    File.write!(Path.join(dep, "lib/other.ex"), "defmodule LoopDep.Other, do: nil\n")
    port = hold!(Path.join([dir, "_build", "dev"]))

    try do
      reap = Task.async(fn -> mix(dir, ["lagrange.loop", "reap", "--loop", "ab12"]) end)
      assert {:ok, {out, 0}} = Task.yield(reap, 60_000) || Task.shutdown(reap, :brutal_kill)
      assert out =~ "loop ran reap --loop ab12"
      refute out =~ "Compiling"

      help = Task.async(fn -> mix(dir, ["lagrange.loop", "help", "resume"]) end)
      assert {:ok, {out, 0}} = Task.yield(help, 60_000) || Task.shutdown(help, :brutal_kill)
      assert out =~ "loop ran help resume"
      refute out =~ "Compiling"
    after
      Port.close(port)
    end
  end

  # An OS process that holds Mix's lock on `key` until its standard input closes.
  defp hold!(key) do
    script = """
    Mix.start()
    Mix.Sync.Lock.with_lock(hd(System.argv()), fn ->
      IO.puts("held")
      IO.read(:eof)
    end)
    """

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        args: ["-e", script, key]
      ])

    assert_receive {^port, {:data, "held" <> _}}, 30_000
    port
  end

  defp mix(dir, args) do
    env = for {k, _} <- System.get_env(), String.starts_with?(k, "MIX_"), do: {k, nil}

    System.cmd("mix", args,
      cd: dir,
      env: Gatehouse.Tests.ChildEnv.env(env ++ [{"MIX_ENV", "dev"}]),
      stderr_to_stdout: true
    )
  end

  defp focus(dir), do: mix(dir, ["lagrange.focus", "test/a_test.exs"])

  defp mtimes(dir) do
    for path <- Path.wildcard(Path.join(dir, "_build/**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.stat!(path).mtime}
  end
end
