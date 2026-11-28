defmodule Mix.Tasks.Gatehouse.Openspec.CitationsTest do
  # Sync: app_env, node_global -- it sets the :gatehouse root env and the node's Mix.shell.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal "openspec/changes/cite/proposal.md"

  setup %{tmp_dir: root} do
    Gatehouse.Config.put_override(:root, root)
    Mix.shell(Mix.Shell.IO)
    on_exit(fn -> Gatehouse.Config.delete_override(:root) end)

    config(root, [])
    put(root, "lib/a.ex", numbered(20))
    put(root, "lib/b.ex", numbered(20))
    put(root, "lib/gone.ex", numbered(20))

    change(root, "cite", %{
      "proposal.md" =>
        "## Why\n\nRows at `lib/a.ex:10`, `lib/b.ex:10`, `lib/a.ex:2-4` and `lib/a.ex:12` to `:14`.\n",
      "design.md" => "Gone at `lib/gone.ex:3`, new at `lib/new.ex:1`, root at `./lib/a.ex:1`.\n"
    })

    change(root, "archive/2026-11-01-old", %{"proposal.md" => "Old at `lib/a.ex:10`.\n"})
    git_init(root)
    commit(root, "cite")

    put(root, "lib/a.ex", "x\nx\nx\n" <> numbered(20))
    commit(root, "three lines above")
    put(root, "lib/b.ex", String.replace(numbered(20), "line 10\n", "edited\n"))
    File.rm!(Path.join(root, "lib/gone.ex"))
    put(root, "lib/new.ex", numbered(5))
    commit(root, "edit line 10")
    :ok
  end

  defp numbered(n), do: Enum.map_join(1..n, &"line #{&1}\n")

  defp mix(args) do
    Mix.Task.reenable("gatehouse.openspec.citations")
    capture_io(fn -> Mix.Task.run("gatehouse.openspec.citations", args) end)
  end

  defp read(root, path), do: File.read!(Path.join(root, path))

  test "--write shifts a citation outside every hunk and leaves one inside", %{tmp_dir: root} do
    out = mix(["--remap", "--write"])

    assert read(root, @proposal) ==
             "## Why\n\nRows at `lib/a.ex:13`, `lib/b.ex:10`, `lib/a.ex:5-7` and `lib/a.ex:15` to `:17`.\n"

    assert out =~ "#{@proposal}: `lib/a.ex:10` is now `lib/a.ex:13`"
    assert out =~ "#{@proposal}: `lib/b.ex:10` needs a reader"
    assert read(root, "openspec/changes/archive/2026-11-01-old/proposal.md") =~ "`lib/a.ex:10`"
  end

  test "an uncommitted move shifts too, and an untracked file is missing at the base",
       %{tmp_dir: root} do
    put(root, "openspec/changes/cite/design.md", "Untracked at `lib/untracked.ex:2`.\n")
    commit(root, "design")
    put(root, "lib/a.ex", "y\ny\n" <> read(root, "lib/a.ex"))
    put(root, "lib/untracked.ex", numbered(5))

    out = mix(["--remap", "--write"])

    assert read(root, @proposal) =~ "`lib/a.ex:15`"
    assert out =~ "`lib/untracked.ex:2` left: lib/untracked.ex is missing at"
  end

  test "a path missing at the base or now is left and printed, a root path shifts", %{
    tmp_dir: root
  } do
    out = mix(["--remap", "--write"])

    assert read(root, "openspec/changes/cite/design.md") ==
             "Gone at `lib/gone.ex:3`, new at `lib/new.ex:1`, root at `./lib/a.ex:4`.\n"

    assert out =~ "`lib/gone.ex:3` left: no file `lib/gone.ex`"
    assert out =~ "`lib/new.ex:1` left: lib/new.ex is missing at"
  end

  test "without --write it prints the shifts and writes nothing", %{tmp_dir: root} do
    before = read(root, @proposal)

    assert mix(["--remap"]) =~ "`lib/a.ex:10` is now `lib/a.ex:13`"
    assert read(root, @proposal) == before
  end

  test "a document with uncommitted edits is left, so a second run shifts nothing twice",
       %{tmp_dir: root} do
    mix(["--remap", "--write"])
    written = read(root, @proposal)

    assert mix(["--remap", "--write"]) =~ "#{@proposal}: left: it has uncommitted edits"
    assert read(root, @proposal) == written
  end

  test "it refuses to run without --remap" do
    assert_raise Mix.Error, ~r/usage/, fn -> mix(["--write"]) end
  end
end
