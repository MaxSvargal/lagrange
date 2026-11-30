# protects: deployment/FR-359 the loop_host role installs the verdict stream it ships: the writer and the reader
# executable, the stream's directory the loop group's with mode 2775, the stream 0660 and append-only, its rows kept,
# the boot unit naming the stream and enabled; a second converge and a check run change nothing, a file system
# without attributes and a root refused the flag are named, another chattr failure fails the converge, and the flag
# off removes the writer, the reader and the unit and keeps the rows
defmodule LagrangeHost.LoopHostVerdictsInstallTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 5, user: 0, group: 0, write_bins: 2]

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @files Path.join(LagrangeHost.package_roles(), "loop_host/files")

  @bins %{
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
case "$1" in
  is-enabled) [ -e "$STUB_DIR/enabled" ] ;;
  enable) touch "$STUB_DIR/enabled" ;;
  disable) rm -f "$STUB_DIR/enabled" ;;
esac
|,
    "lsattr" => ~S"""
    #!/bin/sh
    [ -e "$STUB_DIR/no_attrs" ] && { echo "lsattr: Operation not supported" >&2; exit 1; }
    [ -e "$2" ] || exit 1
    if [ -e "$STUB_DIR/append_only" ]; then echo "-----a--------e------- $2"; else echo "--------------e------- $2"; fi
    """,
    "chattr" => ~S|#!/bin/sh
echo "chattr $*" >> "$STUB_LOG"
[ -e "$STUB_DIR/eperm" ] && { echo "chattr: Operation not permitted while setting flags on $2" >&2; exit 1; }
[ -e "$STUB_DIR/broken" ] && { echo "chattr: Input/output error while setting flags on $2" >&2; exit 1; }
touch "$STUB_DIR/append_only"
|
  }

  defp paths(dir) do
    %{
      writer: Path.join(dir, "usr/bin/lagrange-verdict"),
      reader: Path.join(dir, "usr/bin/lagrange-verdicts"),
      stream: Path.join(dir, "var/verdicts/stream.jsonl"),
      unit: Path.join(dir, "units/lagrange-verdicts-boot.service")
    }
  end

  defp converge(dir, extra \\ %{}, args \\ []) do
    write_bins(dir, @bins)
    for d <- ["usr/bin", "units"], do: File.mkdir_p!(Path.join(dir, d))
    p = paths(dir)

    vars =
      Map.merge(
        %{
          "lagrange_loop_prepush_owner" => user(),
          "lagrange_loop_group" => group(),
          "lagrange_verdicts_writer" => p.writer,
          "lagrange_verdicts_reader" => p.reader,
          "lagrange_verdicts_stream" => p.stream,
          "lagrange_verdicts_units" => Path.join(dir, "units")
        },
        extra
      )

    play(
      dir,
      vars,
      ["verdicts.yml"],
      [{"STUB_LOG", Path.join(dir, "log")}, {"STUB_DIR", dir}],
      args
    )
  end

  defp mode(path), do: Bitwise.band(File.stat!(path).mode, 0o7777)

  defp log(dir), do: File.read!(Path.join(dir, "log"))

  test "the writer, the reader, the group's directory, the append-only stream and the boot unit",
       %{
         tmp_dir: dir
       } do
    {out, 0} = converge(dir)
    p = paths(dir)

    for {installed, shipped} <- [{p.writer, "lagrange-verdict"}, {p.reader, "lagrange-verdicts"}] do
      assert File.read!(installed) == File.read!(Path.join(@files, shipped)), out
      assert mode(installed) == 0o755
    end

    assert mode(Path.dirname(p.stream)) == 0o2775
    assert mode(p.stream) == 0o660
    assert File.read!(p.stream) == ""
    assert log(dir) =~ "chattr +a #{p.stream}"

    unit = File.read!(p.unit)
    assert unit =~ "Environment=LAGRANGE_VERDICTS=#{p.stream}\n"
    assert unit =~ "ExecStart=#{p.writer} boot\n"
    assert log(dir) =~ "systemctl enable lagrange-verdicts-boot.service"

    # The installed writer appends to the stream the role made, and the reader prints the row.
    env = [{"LAGRANGE_VERDICTS", p.stream}]
    {_, 0} = System.cmd(p.writer, ~w(end prepush aaa r1 0), env: env)
    {rows, 0} = System.cmd(p.reader, [], env: env)
    assert rows =~ ~s("id":"prepush:aaa:r1")

    File.write!(Path.join(dir, "log"), "")
    {again, 0} = converge(dir)
    assert again =~ ~r/changed=0\s/, again
    refute log(dir) =~ "chattr"
    assert File.read!(p.stream) =~ "prepush:aaa:r1"
  end

  test "a check run on a fresh host passes and writes nothing", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{}, ["--check"])
    p = paths(dir)

    assert out =~ ~r/failed=0\s/, out
    refute File.exists?(p.writer)
    refute File.exists?(Path.dirname(p.stream))
    refute File.exists?(p.unit)
    refute log(dir) =~ ~r/chattr|systemctl (enable|daemon-reload)/
  end

  test "a file system without attributes keeps the stream at 0660 and the converge names it", %{
    tmp_dir: dir
  } do
    File.touch!(Path.join(dir, "no_attrs"))
    {out, 0} = converge(dir)
    p = paths(dir)

    assert mode(p.stream) == 0o660
    assert out =~ "cannot be made append-only here"
    refute log(dir) =~ "chattr"
  end

  @tag scenario: "deployment/FR-1525/S1"
  test "a root refused the flag, as in a rootless container, keeps the stream at 0660, names it and converges again to no change",
       %{tmp_dir: dir} do
    File.touch!(Path.join(dir, "eperm"))
    {out, 0} = converge(dir)
    p = paths(dir)

    assert out =~ ~r/failed=0\s/, out
    assert mode(p.stream) == 0o660
    assert out =~ "cannot be made append-only here (chattr: Operation not permitted"
    assert log(dir) =~ "chattr +a #{p.stream}"

    {again, 0} = converge(dir)
    assert again =~ ~r/changed=0\s/, again
  end

  test "any other chattr failure fails the converge", %{tmp_dir: dir} do
    File.touch!(Path.join(dir, "broken"))
    {out, status} = converge(dir)

    assert status != 0, out
    assert out =~ "Input/output error"
  end

  test "off, the writer, the reader and the boot unit go and the rows stay", %{tmp_dir: dir} do
    {_, 0} = converge(dir)
    p = paths(dir)
    File.write!(p.stream, ~s({"row":"verdict","id":"prepush:aaa:r1"}\n))

    {out, 0} = converge(dir, %{"lagrange_verdicts" => false})

    refute File.exists?(p.writer), out
    refute File.exists?(p.reader)
    refute File.exists?(p.unit)
    assert log(dir) =~ "systemctl disable lagrange-verdicts-boot.service"
    assert File.read!(p.stream) =~ "prepush:aaa:r1"
  end
end
