# protects: testing/FR-2057 a gate tree copy is whole or absent and keeps every file's mtime
defmodule Gatehouse.TreeTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @old {{2020, 1, 1}, {0, 0, 0}}
  @script Path.expand("../../priv/bin/gatehouse-clone-tree", __DIR__)

  setup %{tmp_dir: dir} do
    from = Path.join([dir, "checkout", "_build"])
    file = Path.join(from, "dev/lib/a/a.beam")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "a")
    File.touch!(file, @old)
    File.write!(Path.join(dir, "checkout/mix.lock"), "source lock\n")

    target = Path.join(dir, "gate")
    File.mkdir_p!(target)
    File.write!(Path.join(target, "mix.lock"), "target lock\n")

    {:ok, from: from, target: target, to: Path.join(target, "_build")}
  end

  @tag scenario: "testing/FR-2057/S1"
  test "a clone keeps mtimes and stamps the build", %{from: from, to: to} do
    assert :ok = Gatehouse.Tree.clone(from, to)

    assert mtime(Path.join(to, "dev/lib/a/a.beam")) == @old
    stamp = File.read!(Path.join(to, ".gatehouse-clone"))
    hash = Base.encode16(:crypto.hash(:sha256, "source lock\n"), case: :lower)
    assert stamp =~ "source=#{from}\n"
    assert stamp =~ "mix_lock_sha256=#{hash}\n"
  end

  @tag scenario: "testing/FR-2057/S2"
  test "a cp without copy-on-write still keeps mtimes", %{tmp_dir: dir, from: from, to: to} do
    log = Path.join(dir, "cp.log")

    path =
      shim(dir, """
      echo "$*" >> "#{log}"
      for a in "$@"; do case "$a" in -c|--reflink*) exit 1;; esac; done
      exec "#{System.find_executable("cp")}" "$@"
      """)

    assert {_, 0} = System.cmd(@script, [from, to], env: path, stderr_to_stdout: true)

    assert log |> File.read!() |> String.split("\n", trim: true) |> List.last() =~ ~r/^-p -R /
    assert mtime(Path.join(to, "dev/lib/a/a.beam")) == @old
  end

  @tag scenario: "testing/FR-2057/S3"
  test "a failed copy leaves nothing", %{tmp_dir: dir, from: from, target: target, to: to} do
    path =
      shim(dir, """
      for a in "$@"; do last=$a; done
      mkdir -p "$last" && echo half > "$last/half"
      exit 1
      """)

    assert {_, status} = System.cmd(@script, [from, to], env: path, stderr_to_stdout: true)

    assert status != 0
    refute File.exists?(to)
    assert File.ls!(target) == ["mix.lock"]
  end

  defp shim(dir, body) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "cp"), "#!/bin/sh\n" <> body)
    File.chmod!(Path.join(bin, "cp"), 0o755)
    [{"PATH", bin <> ":" <> System.get_env("PATH", "")}]
  end

  defp mtime(file), do: File.stat!(file, time: :universal).mtime
end
