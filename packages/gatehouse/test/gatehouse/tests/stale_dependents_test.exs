defmodule Gatehouse.Tests.StaleDependentsTest do
  @moduledoc "`testing/FR-1547`: a package build rebuilds the dependents of a moved dependency."
  # protects: a lane directory's compile removes the stamp of a stale dependent and then compiles whole
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 120_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock %{
    a: {:hex, :a, "1.1.0", "a", [:mix], [], "hexpm", "a"},
    b: {:hex, :b, "0.2.0", "b", [:mix], [{:a, "~> 1.0", [hex: :a]}], "hexpm", "b"}
  }

  # A `mix` ahead on the lanes' PATH: `compile` logs its arguments and whether
  # the stamp of `b` was still there when it ran.
  setup %{tmp_dir: root} do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)
    log = Path.join(root, "compiles.log")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    [ "$1" = compile ] || exit 0
    shift
    if [ -f "$PWD/_build/test/lib/b/.mix/compile.elixir_scm" ]; then stamp=kept; else stamp=removed; fi
    echo "compile args=[$*] b=$stamp" >> "$STUB_LOG"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    File.write!(Path.join(root, "mix.lock"), inspect(@lock, limit: :infinity))
    File.mkdir_p!(Path.join(root, "pkg"))

    env = [
      {"MIX_ENV", "test"},
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"STUB_LOG", log}
    ]

    %{root: root, env: env, log: log}
  end

  defp built(root, app, entry, at) do
    path =
      Path.join([root, "pkg/_build/test/lib", Atom.to_string(app), ".mix/compile.elixir_scm"])

    File.mkdir_p!(Path.dirname(path))
    File.write!(path, :erlang.term_to_binary({2, {"1.20.4", ~c"29"}, Hex.SCM, entry}))
    File.touch!(path, at)
  end

  defp compile(root, env, log) do
    assert :ok = Lanes.compile_lane_dirs([{"pkg", "pkg", [], env}], root, nil, 1)
    log |> File.read!() |> String.split("\n", trim: true)
  end

  @tag scenario: "testing/FR-1547/S1"
  test "a moved dependency rebuilds its dependents", %{root: root, env: env, log: log} do
    built(root, :a, put_elem(@lock.a, 2, "1.0.0"), 100)
    built(root, :b, @lock.b, 200)

    assert compile(root, env, log) == ["compile args=[--force] b=removed"]
  end

  @tag scenario: "testing/FR-1547/S2"
  test "a half raised build is found", %{root: root, env: env, log: log} do
    built(root, :a, @lock.a, 300)
    built(root, :b, @lock.b, 200)

    assert compile(root, env, log) == ["compile args=[--force] b=removed"]
  end

  @tag scenario: "testing/FR-1547/S3"
  test "an unmoved lock removes nothing", %{root: root, env: env, log: log} do
    built(root, :a, @lock.a, 100)
    built(root, :b, @lock.b, 200)

    assert compile(root, env, log) == ["compile args=[] b=kept"]
  end
end
