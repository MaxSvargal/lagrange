defmodule Gatehouse.OpenSpec.ClaudePlugin.ContractGuardTest do
  @moduledoc """
  The checkout's own agent settings enable the plugin, and the plugin's hook
  file refuses an agent's write to a change's `contract.yaml` (`testing/FR-1035`,
  `verification/FR-1337`). The hooks run as the plugin names them, with
  `CLAUDE_PLUGIN_ROOT` at the package and `CLAUDE_PROJECT_DIR` at the checkout.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1035

  @checkout Path.expand("../../../..", __DIR__)
  @settings Path.join(@checkout, ".claude/settings.json")
  @package Path.expand("../..", __DIR__)
  @hooks Path.join(@package, "priv/claude_plugin/hooks/hooks.json")

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp settings, do: JSON.decode!(File.read!(@settings))

  defp write_hooks(tool) do
    for entry <- JSON.decode!(File.read!(@hooks))["hooks"]["PreToolUse"] || [],
        Regex.match?(~r/^(?:#{entry["matcher"]})$/, tool),
        hook <- entry["hooks"],
        do: hook["command"]
  end

  defp write(dir, tool, path), do: write_file(dir, tool, Path.join(@checkout, path))

  defp write_file(dir, tool, file_path, project \\ @checkout) do
    input =
      JSON.encode!(%{
        hook_event_name: "PreToolUse",
        tool_name: tool,
        tool_input: %{file_path: file_path, content: "x"},
        cwd: @checkout
      })

    file = Path.join(dir, "input.json")
    File.write!(file, input)

    for command <- write_hooks(tool) do
      System.cmd("bash", ["-c", ~s(#{command} < "$0" 2>&1), file],
        env: [{"CLAUDE_PROJECT_DIR", project}, {"CLAUDE_PLUGIN_ROOT", @package}]
      )
    end
  end

  test "the settings enable the plugin from this repository's marketplace" do
    assert settings()["enabledPlugins"]["gatehouse-openspec@gatehouse"] == true
    assert settings()["extraKnownMarketplaces"]["gatehouse"]
  end

  @tag scenario: "verification/FR-1337/S4"
  test "verification/FR-1337/S4 the plugin registers the guard for every write tool, the settings no hook",
       %{tmp_dir: dir} do
    for tool <- ["Write", "Edit", "MultiEdit", "NotebookEdit"] do
      assert Enum.any?(write_hooks(tool), &String.ends_with?(&1, "/contract-guard.sh")), tool
    end

    assert Enum.any?(write(dir, "Edit", "openspec/changes/x/contract.yaml"), &(elem(&1, 1) == 2))
    refute Map.has_key?(settings(), "hooks")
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

  describe "a change's status (verification/FR-1342)" do
    # A repository under the test's directory whose HEAD holds the change
    # `x` at `head` (or not at all with nil) and whose working tree holds
    # it at `tree`.
    defp write_change(dir, tool, head, tree),
      do: write_file(dir, tool, change!(dir, head, tree), Path.join(dir, "repo"))

    defp change!(dir, head, tree) do
      repo = Path.join(dir, "repo")
      meta = Path.join(repo, "openspec/changes/x/.openspec.yaml")
      File.mkdir_p!(Path.dirname(meta))
      git!(repo, ["init", "-q", "-b", "main"])
      File.write!(Path.join(repo, ".gatehouse.exs"), "[]\n")

      if head, do: File.write!(meta, "schema: lagrange\nstatus: #{head}\n")

      git!(repo, ["add", "-A"])
      git!(repo, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
      File.write!(meta, "schema: lagrange\nstatus: #{tree}\n")
      Path.join(repo, "openspec/changes/x/contract.yaml")
    end

    defp git!(dir, args) do
      {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
      out
    end

    @tag scenario: "testing/FR-1035/S1"
    test "testing/FR-1035/S1 an approved change's contract.yaml is refused naming its status",
         %{tmp_dir: dir} do
      results = write_change(dir, "Edit", "approved", "approved")

      assert Enum.any?(results, fn {out, status} ->
               status == 2 and out =~ "openspec/templates/scr.md" and out =~ "at status approved"
             end)
    end

    @tag scenario: "testing/FR-1035/S3"
    test "testing/FR-1035/S3 a new draft's contract.yaml passes", %{tmp_dir: dir} do
      results = write_change(dir, "Write", nil, "draft")

      assert [_ | _] = results
      for {out, status} <- results, do: assert(status == 0, out)
    end

    test "a draft that HEAD holds as a draft passes", %{tmp_dir: dir} do
      for {out, status} <- write_change(dir, "Write", "draft", "\"draft\"  # open"),
          do: assert(status == 0, out)
    end

    test "a change moved back to draft from approved is refused", %{tmp_dir: dir} do
      assert Enum.any?(
               write_change(dir, "Write", "approved", "draft"),
               &(elem(&1, 1) == 2)
             )
    end
  end
end
