defmodule Gatehouse.OpenSpec.LaneProtocolIdsTest do
  # protects: the lane protocol, which every role prompt names, tells the agent to run id_next and to claim a hand-picked id (verification/FR-1159)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.SkillsInstall

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @shipped Path.expand("../../../priv/claude_plugin/skills", __DIR__)
  @skill "lagrange-lane-protocol/SKILL.md"

  defp section(text) do
    [_, rest] = String.split(text, "## Requirement ids\n", parts: 2)
    rest |> String.split("\n## ", parts: 2) |> hd()
  end

  @tag scenario: "verification/FR-1159/S1"
  test "the protocol has a requirement-ids section naming the commands" do
    section = @shipped |> Path.join(@skill) |> File.read!() |> section()

    assert section =~ "mix gatehouse.openspec.id_next CAPABILITY"
    assert section =~ "--claim ID"
    assert section =~ ~r/never pick one by/i
  end

  @tag scenario: "verification/FR-1159/S2"
  test "the copies installed for Claude and Cursor carry the section", %{tmp_dir: dir} do
    project = Path.join(dir, "project")
    File.mkdir_p!(project)

    result =
      SkillsInstall.run(:install,
        root: project,
        agents: [:claude, :cursor],
        source: @shipped,
        scope: :project,
        loop?: false
      )

    assert result.reports == []
    shipped = @shipped |> Path.join(@skill) |> File.read!() |> section()
    installed = project |> Path.join(".claude/skills/#{@skill}") |> File.read!() |> section()
    assert installed == shipped
  end
end
