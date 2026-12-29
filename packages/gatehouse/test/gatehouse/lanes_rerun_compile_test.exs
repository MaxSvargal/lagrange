defmodule Gatehouse.Tests.LanesRerunCompileTest do
  @moduledoc "`testing/FR-1329`: lanes held back by a red run compile no directory a second time."
  # protects: the held-back rerun of a run compiles nothing its first pass compiled
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A `mix` ahead on PATH that logs the directory of each `compile` and runs the real one.
  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    real = System.find_executable("mix")
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    [ "$1" = compile ] && echo "$PWD" >> "#{root}/compiles"
    exec "#{real}" "$@"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    path = bin <> ":" <> System.get_env("PATH")

    # One lane at a time, so the lanes after the first are still queued when it
    # fails: a pool of the test's own, passed as `slots:`, never the node's.
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    # Each lane's machine slot comes from a heavy port block of the test's own.
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())

    %{root: root, path: path, pool: pool}
  end

  # An app whose one test file runs `body`; `a` fails its first run and passes alone.
  defp app(root, name, body) do
    File.mkdir_p!(Path.join(root, "#{name}/test"))
    File.mkdir_p!(Path.join(root, "#{name}/lib"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "#{name}/test/#{name}_test.exs"), """
    defmodule #{Macro.camelize(name)}.OneTest do
      use ExUnit.Case, async: true

    #{body}
    end
    """)
  end

  defp passing(root, name) do
    app(root, name, ~s|  test "passes" do\n    assert true\n  end|)
  end

  defp failing_once(root, name) do
    app(root, name, """
      test "fails on its first run only" do
        counter = Path.expand("../runs.count", __DIR__)
        File.write!(counter, "run\\n", [:append])
        refute counter |> File.read!() |> String.split("\\n", trim: true) |> length() == 1
      end
    """)
  end

  defp lanes(path) do
    for name <- ~w(a b c), do: {name, name, [], [{"MIX_ENV", "test"}, {"PATH", path}]}
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  defp compiles(root) do
    root
    |> Path.join("compiles")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&Path.basename/1)
    |> Enum.sort()
  end

  @tag scenario: "testing/FR-1329/S1"
  test "the rerun compiles no directory again", %{root: root, path: path, pool: pool} do
    failing_once(root, "a")
    passing(root, "b")
    passing(root, "c")

    assert {:warned, _} =
             Lanes.run(lanes(path), nil,
               root: root,
               compile: false,
               alone_reruns: 3,
               slots: pool,
               keep_going: false
             )

    # b and c were held back by the red a and ran in the rerun.
    assert Enum.any?(shell_lines(), &(&1 =~ "starting b, c"))
    assert compiles(root) == ~w(a b c)
  end

  @tag scenario: "testing/FR-1329/S2"
  test "a first-pass compile failure is final", %{root: root, path: path, pool: pool} do
    passing(root, "a")
    passing(root, "b")
    passing(root, "c")

    File.write!(Path.join(root, "c/lib/broken.ex"), """
    defmodule C.Broken do
      def call, do: not_defined_here()
    end
    """)

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(lanes(path), nil, root: root, compile: false, alone_reruns: 3, slots: pool)
      end

    assert error.message =~ "no lane started"
    assert error.message =~ ~r/^c:$/m
    assert error.message =~ "not_defined_here"
    assert compiles(root) == ~w(a b c)
  end
end
