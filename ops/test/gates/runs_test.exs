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
end
