# protects: coding-loop/FR-1933 a coder's read through Bash is capped to a
# number of lines with one line naming the cut and how to read a range, its
# exit status kept; a command that is not only reads, writes a file or holds a
# here-document runs unchanged, and turn-waits refusals still come first.
defmodule Lagrange.Loop.ReadCapHookTest do
  use ExUnit.Case, async: true

  @hooks Path.expand("../../../priv/hooks", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Runs `hook` on a Bash call's PreToolUse input: {exit status, stdout, stderr}.
  defp hook(dir, name, command) do
    file = Path.join(dir, "input-#{System.unique_integer([:positive])}.json")

    File.write!(
      file,
      JSON.encode!(%{
        "hook_event_name" => "PreToolUse",
        "tool_name" => "Bash",
        "tool_input" => %{"command" => command, "timeout" => 600_000}
      })
    )

    out = Path.join(dir, "out-#{System.unique_integer([:positive])}")
    err = out <> ".err"

    {_, status} =
      System.cmd("bash", [
        "-c",
        ~s("$0" < "$1" > "$2" 2> "$3"),
        Path.join(@hooks, name),
        file,
        out,
        err
      ])

    {status, File.read!(out), File.read!(err)}
  end

  defp rewritten!(dir, command) do
    assert {0, out, ""} = hook(dir, "read-cap.sh", command)
    assert {:ok, decoded} = JSON.decode(out), "#{inspect(command)} was not rewritten"

    assert %{
             "hookEventName" => "PreToolUse",
             "permissionDecision" => "allow",
             "updatedInput" => %{"command" => new, "timeout" => 600_000}
           } = decoded["hookSpecificOutput"]

    new
  end

  defp untouched!(dir, command) do
    assert hook(dir, "read-cap.sh", command) == {0, "", ""}, command
  end

  # Runs a rewritten command in `dir`: {exit status, output lines}.
  defp sh(dir, command) do
    {out, status} = System.cmd("bash", ["-c", command], cd: dir, stderr_to_stdout: true)
    {status, String.split(out, "\n", trim: true)}
  end

  defp numbers!(dir, n) do
    File.write!(Path.join(dir, "big.txt"), Enum.map_join(1..n, "", &"line #{&1}\n"))
  end

  @tag scenario: "coding-loop/FR-1933/S1"
  test "a long file read stops at 150 lines and names the cut and the range read", %{tmp_dir: dir} do
    numbers!(dir, 400)

    for command <- [
          "cat big.txt",
          "cd #{dir} && sed -n '1,400p' big.txt",
          "for f in big.txt; do nl $f; done"
        ] do
      {0, lines} = sh(dir, rewritten!(dir, command))
      assert length(lines) == 151, command

      assert List.last(lines) =~
               "[read-cap: 150 of 400 lines shown; read a range: the Read tool with offset and limit"
    end

    {0, short} = sh(dir, rewritten!(dir, "head -n 20 big.txt"))
    assert length(short) == 20
    refute Enum.any?(short, &(&1 =~ "read-cap"))
  end

  @tag scenario: "coding-loop/FR-1933/S2"
  test "a search or listing stops at 60 lines and keeps its exit status", %{tmp_dir: dir} do
    numbers!(dir, 400)

    {0, lines} = sh(dir, rewritten!(dir, "grep -n line big.txt"))
    assert length(lines) == 61
    assert List.last(lines) =~ "[read-cap: 60 of 400 lines shown"

    assert {1, []} = sh(dir, rewritten!(dir, "grep -n nothing-here big.txt"))
    assert {status, _} = sh(dir, rewritten!(dir, "cat missing.txt"))
    assert status != 0
  end

  @tag scenario: "coding-loop/FR-1933/S3"
  test "a command that is not only reads, writes a file or holds a here-document runs unchanged",
       %{tmp_dir: dir} do
    for command <- [
          "mix test test/a_test.exs",
          "cat a.ex && mix format",
          "cat big.txt > copy.txt",
          "cat <<EOF\nx\nEOF",
          "sed -i 's/a/b/' lib/a.ex",
          "echo $(cat big.txt)",
          "tail -f log/gate.log",
          "git -C /wt status --short"
        ] do
      untouched!(dir, command)
    end
  end

  @tag scenario: "coding-loop/FR-1933/S4"
  test "turn-waits refuses first and hands every other read to the cap", %{tmp_dir: dir} do
    assert {2, "", err} = hook(dir, "turn-waits.sh", "cd /wt && mix precommit")
    assert err =~ "turn-waits: gate refused."

    assert {0, out, ""} = hook(dir, "turn-waits.sh", "grep -n sleep lib/a.ex")

    assert %{"hookSpecificOutput" => %{"updatedInput" => %{"command" => command}}} =
             JSON.decode!(out)

    assert command =~ "grep -n sleep lib/a.ex"
    assert hook(dir, "turn-waits.sh", "mix gatehouse.affected --since HEAD") == {0, "", ""}
  end
end
