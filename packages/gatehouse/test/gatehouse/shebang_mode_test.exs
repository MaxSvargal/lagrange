defmodule Gatehouse.ShebangModeTest do
  @moduledoc "`testing/FR-1237`: a script committed without its mode fails a static step."
  # protects: a script that starts with `#!` and is committed at mode 100644,
  # which fails only when a host runs it, long after the static tier passed.
  use ExUnit.Case, async: true

  alias Gatehouse.{GitFixture, ShebangMode}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script "#!/usr/bin/env python3\nprint('x')\n"

  @tag scenario: "testing/FR-1237/S1"
  test "a script at mode 100644 fails, naming the file and the command that sets the mode", %{
    tmp_dir: dir
  } do
    GitFixture.repo!(dir, %{"roles/x/files/render-roles.py" => @script, "a.txt" => "a\n"})

    assert {:error, message} = ShebangMode.run(dir)
    assert message =~ "roles/x/files/render-roles.py"
    assert message =~ "git update-index --chmod=+x roles/x/files/render-roles.py"
    refute message =~ "a.txt"
  end

  @tag scenario: "testing/FR-1237/S1"
  test "it reads the index, not the work tree", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"run.sh" => @script})
    # Executable in the work tree only: the commit still holds 100644.
    File.chmod!(Path.join(dir, "run.sh"), 0o755)

    assert {:error, message} = ShebangMode.run(dir)
    assert message =~ "run.sh"
  end

  @tag scenario: "testing/FR-1237/S1"
  test "a script staged at mode 100755 passes", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"run.sh" => @script})
    GitFixture.git!(dir, ["update-index", "--chmod=+x", "run.sh"])

    assert ShebangMode.run(dir) == :ok
  end

  @tag scenario: "testing/FR-1237/S1"
  test "a path the project allows keeps mode 100644", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"t/x.j2" => @script, "bin/run.sh" => @script})

    assert {:error, message} = ShebangMode.run(dir, allow: ["**/*.j2"])
    assert message =~ "bin/run.sh"
    refute message =~ "x.j2"
  end

  @tag scenario: "testing/FR-1237/S2"
  test "a data file at mode 100644 with no shebang is not named", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"data.json" => "{}\n", "empty.txt" => "", "notes.md" => "# #!\n"})

    assert ShebangMode.run(dir) == :ok
  end
end
