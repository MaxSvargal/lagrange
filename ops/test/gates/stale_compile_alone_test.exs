defmodule Ops.Gates.StaleCompileAloneTest do
  @moduledoc "`testing/FR-1547`: the boundary step compiles a kernel package whole after marking its stale dependents."
  # protects: a stale dependent's stamp is removed and the kernel compile runs with --force; an unmoved lock keeps both
  use ExUnit.Case, async: true

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @package "packages/lagrange_resource"

  @lock %{
    a: {:hex, :a, "1.1.0", "a", [:mix], [], "hexpm", "a"},
    b: {:hex, :b, "0.2.0", "b", [:mix], [{:a, "~> 1.0", [hex: :a]}], "hexpm", "b"}
  }

  setup %{tmp_dir: root} do
    log = Path.join(root, "mix.log")
    mix = Path.join(root, "stub_mix")

    File.write!(mix, """
    #!/bin/sh
    if [ -f "$PWD/_build/test/lib/b/.mix/compile.elixir_scm" ]; then stamp=kept; else stamp=removed; fi
    echo "args=[$*] b=$stamp" >> "#{log}"
    """)

    File.chmod!(mix, 0o755)
    File.write!(Path.join(root, "mix.lock"), inspect(@lock, limit: :infinity))
    dir = Path.join(root, @package)
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule LagrangeResource.MixProject do
      use Mix.Project

      def project,
        do: [app: :lagrange_resource, version: "0.0.0", compilers: [:boundary | Mix.compilers()], deps: []]
    end
    """)

    manifest = Path.join(dir, "_build/test/lib/lagrange_resource/.mix")
    File.mkdir_p!(manifest)
    File.write!(Path.join(manifest, "compile.boundary_references"), "")
    Application.load(:boundary)
    version = to_string(Application.spec(:boundary, :vsn))

    File.write!(
      Path.join(manifest, "compile.boundary_view_v2"),
      :erlang.term_to_binary(%{version: version})
    )

    %{mix: mix, log: log}
  end

  defp built(root, app, entry, at) do
    path =
      Path.join([
        root,
        @package,
        "_build/test/lib",
        Atom.to_string(app),
        ".mix/compile.elixir_scm"
      ])

    File.mkdir_p!(Path.dirname(path))
    File.write!(path, :erlang.term_to_binary({2, {"1.20.4", ~c"29"}, Hex.SCM, entry}))
    File.touch!(path, at)
  end

  defp compiled(root, mix, log) do
    Runs.boundary_packages([], root, mix: mix)
    log |> File.read!() |> String.split("\n", trim: true)
  end

  @tag scenario: "testing/FR-1547/S1"
  test "a stale package is compiled with --force after its stamp is removed", %{
    tmp_dir: root,
    mix: mix,
    log: log
  } do
    built(root, :a, put_elem(@lock.a, 2, "1.0.0"), 100)
    built(root, :b, @lock.b, 200)

    assert compiled(root, mix, log) == [
             "args=[compile --no-protocol-consolidation --warnings-as-errors --force] b=removed"
           ]
  end

  @tag scenario: "testing/FR-1547/S3"
  test "an unmoved lock compiles without --force", %{tmp_dir: root, mix: mix, log: log} do
    built(root, :a, @lock.a, 100)
    built(root, :b, @lock.b, 200)

    assert compiled(root, mix, log) == [
             "args=[compile --no-protocol-consolidation --warnings-as-errors] b=kept"
           ]
  end
end
