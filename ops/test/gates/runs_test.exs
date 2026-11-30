defmodule Ops.Gates.RunsTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix """
  defmodule Scratch.MixProject do
    use Mix.Project

    def project do
      [
        app: :scratch,
        version: "0.0.0",
        compilers: [:boundary | Mix.compilers()],
        deps: [{:boundary, path: "#{Mix.Project.deps_paths().boundary}", runtime: false}]
      ]
    end
  end
  """

  @broken """
  defmodule Scratch do
    use Boundary, top_level?: true, check: [in: false, out: false]
    def hi, do: missing_on_purpose()
  end
  """

  @tag subject: "testing/FR-924/S1"
  test "a package that does not compile fails the boundary step and is named", %{tmp_dir: root} do
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "mix.exs"), @mix)
    File.write!(Path.join(dir, "lib/scratch.ex"), @broken)

    error = assert_raise Mix.Error, fn -> Runs.boundary_packages([], root) end

    assert error.message =~ "packages/scratch: does not compile"
    assert error.message =~ "missing_on_purpose"
  end

  @gettext_mix """
  defmodule Catalogued.MixProject do
    use Mix.Project

    def project do
      [
        app: :catalogued,
        version: "0.0.0",
        gettext: [write_reference_line_numbers: false],
        deps: [
          {:gettext, path: "#{Path.join(Mix.Project.deps_path(), "gettext")}"},
          {:expo, path: "#{Path.join(Mix.Project.deps_path(), "expo")}", override: true}
        ]
      ]
    end
  end
  """

  defp catalogued(root, msgids) do
    dir = Path.join(root, "packages/catalogued")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "priv/gettext/ru/LC_MESSAGES"))
    File.write!(Path.join(dir, "mix.exs"), @gettext_mix)

    File.write!(Path.join(dir, "lib/catalogued.ex"), """
    defmodule Catalogued.Gettext do
      use Gettext.Backend, otp_app: :catalogued
    end

    defmodule Catalogued do
      use Gettext, backend: Catalogued.Gettext
      def labels, do: [#{Enum.map_join(msgids, ", ", &~s[gettext("#{&1}")])}]
    end
    """)

    dir
  end

  test "a catalogue a fresh extract and merge would change fails the gettext step, naming its file",
       %{tmp_dir: root} do
    dir = catalogued(root, ["Chat", "Saved"])

    assert {_, 0} =
             System.cmd("mix", ["gettext.extract", "--merge"],
               cd: dir,
               env: [{"MIX_ENV", "test"}],
               stderr_to_stdout: true
             )

    assert :ok = Runs.catalogues(root)

    catalogued(root, ["Saved"])

    error = assert_raise Mix.Error, fn -> Runs.catalogues(root) end
    assert error.message =~ "packages/catalogued: a fresh extract differs"
    assert error.message =~ "priv/gettext/default.pot"

    System.cmd("mix", ["gettext.extract"], cd: dir, env: [{"MIX_ENV", "test"}])

    error = assert_raise Mix.Error, fn -> Runs.catalogues(root) end

    assert error.message =~
             "packages/catalogued: priv/gettext/ru/LC_MESSAGES/default.po is unmerged"
  end

  @stale_lock %{
    a: {:hex, :a, "1.1.0", "a", [:mix], [], "hexpm", "a"},
    b: {:hex, :b, "0.2.0", "b", [:mix], [{:a, "~> 1.0", [hex: :a]}], "hexpm", "b"}
  }

  # A `mix` that logs whether the stamp of `b` was still there when it ran.
  defp stale_stub(root) do
    log = Path.join(root, "mix.log")
    mix = Path.join(root, "stub_mix")

    File.write!(mix, """
    #!/bin/sh
    if [ -f "$PWD/_build/test/lib/b/.mix/compile.elixir_scm" ]; then stamp=kept; else stamp=removed; fi
    echo "$1 b=$stamp" >> "#{log}"
    """)

    File.chmod!(mix, 0o755)
    File.write!(Path.join(root, "mix.lock"), inspect(@stale_lock, limit: :infinity))
    {mix, log}
  end

  # `b` listed `a` at 1.0.0 when it was built; the lock names 1.1.0.
  defp stale_build(dir) do
    for {app, entry, at} <- [
          {:a, put_elem(@stale_lock.a, 2, "1.0.0"), 100},
          {:b, @stale_lock.b, 200}
        ] do
      path = Path.join([dir, "_build/test/lib", Atom.to_string(app), ".mix/compile.elixir_scm"])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, :erlang.term_to_binary({2, {"1.20.4", ~c"29"}, Hex.SCM, entry}))
      File.touch!(path, at)
    end
  end

  @tag scenario: "testing/FR-1547/S4"
  test "the gettext extract runs after the stamp of a stale dependent is removed", %{
    tmp_dir: root
  } do
    dir = catalogued(root, ["Chat"])
    {mix, log} = stale_stub(root)
    stale_build(dir)

    Runs.catalogues(root, mix: mix)

    assert File.read!(log) == "do b=removed\n"
  end

  @tag scenario: "testing/FR-1547/S1"
  test "boundary.packages removes the stamp of a stale dependent before its compile", %{
    tmp_dir: root
  } do
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "mix.exs"), @mix)
    File.write!(Path.join(dir, "lib/scratch.ex"), "defmodule Scratch do\nend\n")
    {mix, log} = stale_stub(root)
    stale_build(dir)

    try do
      Runs.boundary_packages([], root, mix: mix)
    rescue
      Mix.Error -> :coverage_or_clean
    end

    assert File.read!(log) == "compile b=removed\n"
  end
end
