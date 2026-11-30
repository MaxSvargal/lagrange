defmodule Gatehouse.SourceRules.DeclaredTest do
  @moduledoc """
  `testing/FR-1625` -- a declared row names each file outside `only:` whose
  first matching line it finds, under its `when:`, `unless:`, `code:` and
  `exact:` keys, and the step runs the rows the config's file lists.
  """
  # protects: testing/FR-1625
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules
  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp check(dir, opts),
    do: Declared.row("r", [in: ["lib/**/*.ex"], message: "m"] ++ opts).check.(dir)

  @tag scenario: "testing/FR-1625/S2"
  test "a match outside only: is named at its first line, an allowed one is not", %{tmp_dir: dir} do
    put(dir, "lib/a.ex", "x\n:crypto.hash(1)\n:crypto.hash(2)\n")
    put(dir, "lib/digest.ex", ":crypto.hash(3)\n")

    assert check(dir, match: ~r/:crypto\.hash/, only: ["lib/digest.ex"]) ==
             [%{file: "lib/a.ex", line: 2, message: "m"}]

    File.rm!(Path.join(dir, "lib/a.ex"))
    put(dir, "lib/digest.ex", "none\n")

    assert [%{file: "lib/digest.ex", line: nil}] =
             check(dir, match: ~r/:crypto\.hash/, only: ["lib/digest.ex"], exact: true)
  end

  test "when: and unless: judge the whole file, code: skips prose", %{tmp_dir: dir} do
    put(dir, "lib/a.ex", "use X, async: true\nFile.cd(x)\n")
    put(dir, "lib/b.ex", "@moduledoc \"\"\"\nFile.cd\n\"\"\"\n# File.cd\nok\n")

    assert [%{file: "lib/a.ex", line: 1}] = check(dir, match: ~r/async: true/, when: ~r/File\.cd/)
    assert check(dir, match: ~r/async: true/, unless: ~r/File\.cd/) == []
    assert [%{file: "lib/a.ex", line: 2}] = check(dir, match: ~r/File\.cd/, code: true)
  end

  test "the step runs the rows of the file the config names", %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", ~s([source_rules: [declared: "rules.exs"]]))

    put(
      dir,
      "rules.exs",
      ~s([no_halt: [in: ["lib/**/*.ex"], match: ~r/halt_now/, message: "halts"]])
    )

    put(dir, "lib/a.ex", "halt_now(1)\n")

    assert [%{file: "lib/a.ex", line: 1, message: "halts"}] =
             SourceRules.findings([Declared], dir, "no_halt", config_root: dir)
  end
end
