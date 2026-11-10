defmodule Gatehouse.OpenSpec.ClaudePlugin.ContractGuardTest do
  @moduledoc """
  The checkout's own agent settings enable the plugin and refuse an agent's
  write to a change's `contract.yaml` (`testing/FR-1035`). The hooks run as
  the settings name them, with `CLAUDE_PROJECT_DIR` at the checkout.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1035

  @checkout Path.expand("../../../..", __DIR__)
  @settings Path.join(@checkout, ".claude/settings.json")

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp settings, do: JSON.decode!(File.read!(@settings))

  defp write_hooks(tool) do
    for entry <- settings()["hooks"]["PreToolUse"] || [],
        Regex.match?(~r/^(?:#{entry["matcher"]})$/, tool),
        hook <- entry["hooks"],
        do: hook["command"]
  end

  defp write(dir, tool, path) do
    input =
      JSON.encode!(%{
        hook_event_name: "PreToolUse",
        tool_name: tool,
        tool_input: %{file_path: Path.join(@checkout, path), content: "x"},
        cwd: @checkout
      })

    file = Path.join(dir, "input.json")
    File.write!(file, input)

    for command <- write_hooks(tool) do
      System.cmd("bash", ["-c", ~s(#{command} < "$0" 2>&1), file],
        env: [{"CLAUDE_PROJECT_DIR", @checkout}]
      )
    end
  end

  test "the settings enable the plugin from this repository's marketplace" do
    assert settings()["enabledPlugins"]["gatehouse-openspec@gatehouse"] == true
    assert settings()["extraKnownMarketplaces"]["gatehouse"]
  end

  for tool <- ["Write", "Edit", "MultiEdit"] do
    @tag scenario: "testing/FR-1035/S1"
    test "testing/FR-1035/S1 a #{tool} of a change's contract.yaml is refused naming the SCR template",
         %{tmp_dir: dir} do
      results = write(dir, unquote(tool), "openspec/changes/x/contract.yaml")

      assert [_ | _] = results

      assert Enum.any?(results, fn {out, status} ->
               status == 2 and out =~ "openspec/templates/scr.md"
             end)
    end
  end

  @tag scenario: "testing/FR-1035/S1"
  test "testing/FR-1035/S1 an archived change's contract.yaml is refused too", %{tmp_dir: dir} do
    assert Enum.any?(
             write(dir, "Write", "openspec/changes/archive/x/contract.yaml"),
             &(elem(&1, 1) == 2)
           )
  end

  for path <- [
        "openspec/changes/x/proposed/contract.yaml",
        "openspec/changes/x/tasks.md",
        "lib/contract.yaml"
      ] do
    test "a write to #{path} passes", %{tmp_dir: dir} do
      for {out, status} <- write(dir, "Write", unquote(path)), do: assert(status == 0, out)
    end
  end
end
