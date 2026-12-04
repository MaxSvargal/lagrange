defmodule Gatehouse.OpenSpec.TasksLineTest do
  # protects: gates/FR-079, one parser reads a task line with its indent and lead
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Tasks

  @tag scenario: "gates/FR-079/S1"
  test "gates/FR-079/S1 a top-level numbered task" do
    assert Tasks.line("- [x] 1.2 Write the test") == %{
             box: :ticked,
             id: "1.2",
             text: "Write the test",
             indent: 0,
             lead: "- [x] 1.2 "
           }
  end

  @tag scenario: "gates/FR-079/S2"
  test "gates/FR-079/S2 an indented task in progress" do
    line = "  - [~] Check the log"

    assert %{box: :in_progress, id: nil, indent: 2, lead: lead, text: text} = Tasks.line(line)
    assert lead <> text == line
  end

  test "a dotted number keeps its dot in the lead" do
    line = "- [ ] 1.2. Write the test"

    assert %{id: "1.2", text: "Write the test", lead: "- [ ] 1.2. "} = Tasks.line(line)
  end

  test "parse carries the indent and lead of each task line" do
    body = "## 1. Work\n\n- [ ] 1.1 Build it\n  note\n  - [~] 1.1.1 Sub\n"

    assert [
             %{id: "1.1", indent: 0, lead: "- [ ] 1.1 ", text: "Build it note"},
             %{id: "1.1.1", indent: 2, lead: "  - [~] 1.1.1 "}
           ] = Tasks.parse(body)
  end
end
