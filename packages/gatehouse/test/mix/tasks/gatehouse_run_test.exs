defmodule Mix.Tasks.Gatehouse.RunTest do
  @moduledoc "`mix gatehouse.run` names its base and prints its results (`verification/FR-1005`)."
  # guards: Mix.Tasks.Gatehouse.Run
  # Sync: node_cwd -- the task reads `.gatehouse.exs` from the working directory.
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The task's JSON lines over `args`, run from `dir`; a gate that fails still prints them.
  defp json(dir, args) do
    File.cd!(dir, fn ->
      try do
        Mix.Tasks.Gatehouse.Run.run(args)
      rescue
        Mix.Error -> :failed
      end
    end)

    for line <- lines(), into: %{} do
      result = JSON.decode!(line)
      {result["name"], result}
    end
  end

  defp lines do
    receive do
      {:mix_shell, :info, ["{" <> _ = line]} -> [line | lines()]
      {:mix_shell, _kind, _message} -> lines()
    after
      0 -> []
    end
  end

  @tag scenario: "verification/FR-1005/S1"
  test "--base names the ref the read-only step compares against", %{tmp_dir: dir} do
    config = ~s([base: "develop", readonly: ["guarded.txt"], gates: [precommit: [:readonly]]]\n)
    repo!(dir, %{".gatehouse.exs" => config, "guarded.txt" => "a\n"})
    git!(dir, ["branch", "release"])
    git!(dir, ["checkout", "-q", "-b", "develop"])
    put!(dir, "guarded.txt", "b\n")
    commit!(dir, "develop moves the guarded file")
    git!(dir, ["checkout", "-q", "-b", "work"])

    assert %{"status" => "ok", "findings" => []} = json(dir, ["precommit", "--json"])["readonly"]

    named = json(dir, ["precommit", "--base", "release", "--json"])["readonly"]
    assert named["status"] in ["warned", "failed"]
    assert [%{"message" => message}] = named["findings"]
    assert message =~ "against release"
  end

  @tag scenario: "verification/FR-1005/S2"
  test "--json prints a failed format step with each finding and the step's fix",
       %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[gates: [precommit: [:format]]]\n",
      ".formatter.exs" => ~s([inputs: ["lib/**/*.ex"]]\n),
      "lib/a.ex" => "defmodule A do\nend\n"
    })

    put!(dir, "lib/a.ex", "defmodule  A   do\nend\n")
    Mix.Task.reenable("format")

    assert %{"status" => "failed", "findings" => findings, "fix" => fix} =
             json(dir, ["precommit", "--json"])["format"]

    assert [%{"file" => "lib/a.ex", "line" => nil, "message" => "not formatted"}] = findings
    assert fix == "run `mix format`"
  end

  # A product step that wraps its own test run hands back the run's tail: ExUnit progress dots
  # glued to log lines and to test output, and log timestamps. None of them names a file.
  @tag scenario: "verification/FR-1005/S2"
  test "a finding names a file, never test progress or a log timestamp" do
    message = """
    mix precommit finished with code 1:
    ......................07:55:11.819 [warning] the screen shows a general reason
    09:35:40.977 [warning] a failed sign-in
    .x: x is fine
    ...environment: broken
         stacktrace:
           test/resher/accounts/identity_test.exs:102: (test)
    .gatehouse.exs:4: unknown key
    ../shared/lib/b.ex:7: undefined function
    config/cyrillic_baseline.tsv: lib/a.ex raised to 23 from 21
    Finished in 3975.1 seconds (1899.6s async, 2075.5s sync)
    """

    assert Mix.Tasks.Gatehouse.Run.findings(message) == [
             %{file: "test/resher/accounts/identity_test.exs", line: 102, message: "(test)"},
             %{file: ".gatehouse.exs", line: 4, message: "unknown key"},
             %{file: "../shared/lib/b.ex", line: 7, message: "undefined function"},
             %{
               file: "config/cyrillic_baseline.tsv",
               line: nil,
               message: "lib/a.ex raised to 23 from 21"
             }
           ]
  end

  @tag scenario: "verification/FR-1005/S2"
  test "a message whose lines name no file is one finding with the whole message" do
    message = "......07:55:11.819 [warning] slow\n...environment: broken\n"

    assert [%{file: nil, line: nil, message: text}] = Mix.Tasks.Gatehouse.Run.findings(message)
    assert text == String.trim(message)
  end

  @tag scenario: "verification/FR-1180/S1"
  test "--since scopes a gate other than precommit by the paths changed since the ref",
       %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[gates: [audit: [:format]]]\n",
      ".formatter.exs" => ~s([inputs: ["lib/**/*.ex"]]\n),
      "notes.md" => "n\n"
    })

    Mix.Task.reenable("format")
    base = dir |> git!(["rev-parse", "HEAD"]) |> String.trim()
    put!(dir, "notes.md", "m\n")
    commit!(dir, "notes")

    File.cd!(dir, fn -> Mix.Tasks.Gatehouse.Run.run(["audit", "--since", base]) end)

    assert_received {:mix_shell, :info, ["since " <> _ = line]}
    assert line =~ "1 changed paths scope the steps"
  end

  # A red step at a load over the seat's ceiling is rerun after a wait of up to 10 minutes
  # (`testing/FR-1349`), so the gates above stay inside the test timeout only while the suite
  # reads the load `test_helper.exs` pins, never the machine's.
  test "a gate in this suite reads the pinned load, not a busy machine's", %{tmp_dir: dir} do
    busy = Path.join(dir, "loadavg")
    File.write!(busy, "500.0 500.0 500.0 9/400 4321\n")
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_LOADAVG" => busy})

    assert Gatehouse.HeavyRun.Seat.load() == 0.5
  end

  test "an unknown switch names the usage" do
    assert_raise Mix.Error, ~r/usage: mix gatehouse.run GATE/, fn ->
      Mix.Tasks.Gatehouse.Run.run(["precommit", "--nope"])
    end
  end
end
