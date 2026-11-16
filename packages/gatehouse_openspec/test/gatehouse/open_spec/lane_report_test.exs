defmodule Gatehouse.OpenSpec.LaneReportTest do
  @moduledoc """
  `mix gatehouse.lane.report PATH --json` derives a lane's hand-back from
  git alone (`coding-loop/FR-153`): the head, the commits, the tasks the
  lane ticked with their evidence lines, the ids its diff adds and the
  uncommitted paths. The fixture is a `main` checkout and a linked
  `lane/c` worktree.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-153 (the report a lane's state writes without its agent)

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.LaneReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  ## 1. Widgets

  - [ ] 1.1 Add the widget. Verify S1 and S2.
  - [ ] 1.2 Count the widgets. Verify S3.
  - [ ] 1.3 Run the gates. {no-behavior: gate runs}
  """

  @spec_body """
  # widgets

  ## Requirements

  ### Requirement: `fixture-widgets/FR-6` - a widget has a name

  #### Scenario: named {#fixture-widgets/FR-6/S1}
  - **THEN** it has a name
  """

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    git_init(main)
    put(main, "lib/a.ex", "defmodule A, do: nil\n")
    put(main, "openspec/changes/widget/tasks.md", @tasks)
    put(main, "openspec/specs/widgets/spec.md", @spec_body)
    commit(main, "base")

    lane = Path.join(dir, "lanes/c")
    git(main, ["worktree", "add", "-q", "-b", "lane/c", lane])
    {:ok, main: main, lane: lane}
  end

  @tag scenario: "coding-loop/FR-153/S1"
  test "coding-loop/FR-153/S1 a lane that ended without a message is reported from git", ctx do
    put(ctx.lane, "lib/b.ex", "defmodule B, do: nil\n")

    tick(ctx.lane, "1.1", """
      Fault-injection: `lib/b.ex` -- B returns nil.
      Caught-by: `test/b_test.exs`.
    """)

    commit(ctx.lane, "1.1")
    tick(ctx.lane, "1.2", "")
    commit(ctx.lane, "1.2")

    report = report_json(ctx.main, ctx.lane)

    assert report["head"] == out(ctx.lane, ["rev-parse", "HEAD"])
    assert Enum.map(report["commits"], & &1["subject"]) == ["1.2", "1.1"]
    assert report["changes"] == ["widget"]
    assert report["tasks"]["head"] == report["head"]

    assert [one, two] = report["tasks"]["items"]

    assert %{
             "id" => "1.1",
             "change" => "widget",
             "complete" => true,
             "missing" => [],
             "verify" => "Verify S1 and S2.",
             "fault_injection" => "`lib/b.ex` -- B returns nil.",
             "caught_by" => "`test/b_test.exs`."
           } = one

    assert %{"id" => "1.2", "complete" => false} = two
    assert two["missing"] == ["Fault-injection:", "Caught-by:"]
    assert report["verdicts"] == "none"
    assert report["notes"] == []
    assert report == LaneReport.read(ctx.lane)
  end

  test "a no-behavior task needs no evidence lines, and the text form names what is missing",
       ctx do
    tick(ctx.lane, "1.2", "")
    tick(ctx.lane, "1.3", "")
    commit(ctx.lane, "ticks")

    text =
      capture_io(fn -> Mix.Tasks.Gatehouse.Lane.Report.run([ctx.lane]) end)

    assert text =~ "widget 1.2 missing Fault-injection:, Caught-by:"
    assert text =~ "widget 1.3 complete"
    assert text =~ "verdicts: none"
  end

  @tag scenario: "coding-loop/FR-153/S5"
  test "coding-loop/FR-153/S5 the ids the diff adds and the uncommitted paths", ctx do
    put(
      ctx.lane,
      "openspec/specs/widgets/spec.md",
      @spec_body <>
        """

        ### Requirement: `fixture-widgets/FR-7` - a widget has a size

        #### Scenario: small {#fixture-widgets/FR-7/S1}
        - **THEN** it is small

        #### Scenario: large {#fixture-widgets/FR-7/S2}
        - **THEN** it is large
        """
    )

    commit(ctx.lane, "add FR-7")
    put(ctx.lane, "lib/a.ex", "defmodule A, do: :changed\n")

    report = report_json(ctx.main, ctx.lane)

    assert report["ids"]["head"] == report["head"]

    assert report["ids"]["items"] == [
             "fixture-widgets/FR-7",
             "fixture-widgets/FR-7/S1",
             "fixture-widgets/FR-7/S2"
           ]

    assert report["paths"]["modified"] == ["lib/a.ex"]
    assert report["paths"]["untracked"] == []
  end

  # The path names the lane, so the main checkout runs it as well as the lane.
  defp report_json(_main, lane) do
    json = capture_io(fn -> Mix.Tasks.Gatehouse.Lane.Report.run([lane, "--json"]) end)

    JSON.decode!(json)
  end

  defp tick(lane, id, notes) do
    path = Path.join(lane, "openspec/changes/widget/tasks.md")

    body =
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.map_join("\n", fn line ->
        if String.starts_with?(line, "- [ ] #{id} "),
          do: String.replace(line, "- [ ]", "- [x]") <> trailing(notes),
          else: line
      end)

    File.write!(path, body)
  end

  defp trailing(""), do: ""
  defp trailing(notes), do: "\n" <> String.trim_trailing(notes)

  defp out(dir, args) do
    {text, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(text)
  end
end
