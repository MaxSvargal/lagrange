defmodule Lagrange.Loop.InboxLineTest do
  # protects: coding-loop/FR-2063 every inbox line leads with the id that acts
  # on it, and a loop id is printed only after the label `loop`.
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "the inbox and the answer run mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.Item

  @scr "openspec/changes/c/scr/001-why.md"

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end) end)
  end

  @tag scenario: "coding-loop/FR-2063/S1"
  test "an ask line's first field answers the run", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "wip", @scr => "evidence"}}])

    [run] = runs(loop)
    loop_short = String.slice(run.loop_id, 0, 8)
    refute loop_short == String.slice(run.id, 0, 8)

    lines = root |> loop!(["inbox"]) |> String.split("\n", trim: true)
    [line] = Enum.filter(lines, &String.contains?(&1, "\tc 2.1\t"))
    [first | _] = String.split(line, "\t")

    for l <- lines, String.contains?(l, loop_short) do
      assert l =~ "loop #{loop_short}", "a loop id outside the label `loop`: #{l}"

      assert l |> String.replace("loop #{loop_short}", "") |> String.contains?(loop_short) ==
               false,
             "a loop id outside the label `loop`: #{l}"
    end

    assert loop!(root, ["log", first]) =~ "loop #{run.loop_id} "

    cli = Path.join(dir, "idle-agent")
    File.write!(cli, "#!/bin/sh\nsleep 600\n")
    File.chmod!(cli, 0o755)
    out = loop!(root, ["answer", first, "go on", "--agent-cli", cli])

    assert out =~ "run #{String.slice(run.id, 0, 8)}: answer recorded"

    assert [%{decision: "go on"}] =
             Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))
  end
end
