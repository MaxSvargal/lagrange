defmodule Gatehouse.OpenSpec.ClaudePlugin.DerivedRegionGuardTest do
  @moduledoc """
  The plugin's hook file guards contracts and `ash-derived` regions in every
  project that installs it, with no hooks of the project's own
  (`testing/FR-1205`).
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1205

  @package Path.expand("../..", __DIR__)
  @hooks Path.join(@package, "priv/claude_plugin/hooks/hooks.json")
  @scripts Path.join(@package, "priv/claude_plugin/scripts")
  # verification/FR-1051 specifies this script; fill-the-gate-host-first took its entry out of hooks.json.
  @unregistered ["scoped-tests.sh"]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @spec_text """
  # Spec

  Intro by hand.

  <!-- ash-derived:start resource=Demo.Thing -->
  - attribute `name`
  - attribute `size`
  <!-- ash-derived:end -->

  Notes by hand.
  """

  defp hooks, do: JSON.decode!(File.read!(@hooks))["hooks"]

  defp commands(tool) do
    for entry <- hooks()["PreToolUse"] || [],
        Regex.match?(~r/^(?:#{entry["matcher"]})$/, tool),
        hook <- entry["hooks"],
        do: hook["command"]
  end

  # A product with the plugin installed and no hooks of its own.
  defp product!(dir) do
    product = Path.join(dir, "product")
    File.mkdir_p!(Path.join(product, "openspec/specs/demo"))
    File.write!(Path.join(product, "openspec/specs/demo/spec.md"), @spec_text)
    product
  end

  defp run_hooks(dir, product, tool, tool_input) do
    file = Path.join(dir, "input.json")

    File.write!(
      file,
      JSON.encode!(%{
        hook_event_name: "PreToolUse",
        tool_name: tool,
        tool_input: tool_input,
        cwd: product
      })
    )

    for command <- commands(tool) do
      System.cmd("bash", ["-c", ~s(#{command} < "$0" 2>&1), file],
        env: [{"CLAUDE_PROJECT_DIR", product}, {"CLAUDE_PLUGIN_ROOT", @package}]
      )
    end
  end

  defp refused?(results, text),
    do: Enum.any?(results, fn {out, status} -> status == 2 and out =~ text end)

  defp passed?(results),
    do: results != [] and Enum.all?(results, fn {_, status} -> status == 0 end)

  describe "testing/FR-1205/S1" do
    @describetag scenario: "testing/FR-1205/S1"

    test "an edit of a line between the region's markers is refused naming the sync", %{
      tmp_dir: dir
    } do
      product = product!(dir)
      spec = Path.join(product, "openspec/specs/demo/spec.md")

      results =
        run_hooks(dir, product, "Edit", %{
          file_path: spec,
          old_string: "- attribute `size`",
          new_string: "- attribute `weight`"
        })

      assert refused?(results, "mix openspec.ash.sync")
      assert File.read!(spec) == @spec_text
    end

    test "an edit that takes in a marker, or a Write that drops the region, is refused", %{
      tmp_dir: dir
    } do
      product = product!(dir)
      spec = Path.join(product, "openspec/specs/demo/spec.md")

      assert refused?(
               run_hooks(dir, product, "Edit", %{
                 file_path: spec,
                 old_string: "Intro by hand.\n\n<!-- ash-derived:start",
                 new_string: "Intro.\n\n<!-- ash-derived:start"
               }),
               "mix openspec.ash.sync"
             )

      assert refused?(
               run_hooks(dir, product, "MultiEdit", %{
                 file_path: spec,
                 edits: [
                   %{old_string: "Notes by hand.", new_string: "Notes."},
                   %{old_string: "`name`", new_string: "`title`"}
                 ]
               }),
               "mix openspec.ash.sync"
             )

      assert refused?(
               run_hooks(dir, product, "Write", %{file_path: spec, content: "# Spec\n"}),
               "mix openspec.ash.sync"
             )
    end

    test "an edit wholly outside the region passes", %{tmp_dir: dir} do
      product = product!(dir)
      spec = Path.join(product, "openspec/specs/demo/spec.md")

      assert passed?(
               run_hooks(dir, product, "Edit", %{
                 file_path: spec,
                 old_string: "Notes by hand.",
                 new_string: "Notes, by hand."
               })
             )

      assert passed?(
               run_hooks(dir, product, "Write", %{
                 file_path: spec,
                 content: String.replace(@spec_text, "Intro by hand.", "Intro.")
               })
             )
    end
  end

  describe "testing/FR-1205/S2" do
    @describetag scenario: "testing/FR-1205/S2"

    test "a write to a change's contract is refused naming the SCR template; its proposed contract passes",
         %{tmp_dir: dir} do
      product = product!(dir)
      change = Path.join(product, "openspec/changes/x")
      File.mkdir_p!(Path.join(change, "proposed"))
      File.write!(Path.join(change, ".openspec.yaml"), "schema: lagrange\nstatus: approved\n")

      assert refused?(
               run_hooks(dir, product, "Write", %{
                 file_path: Path.join(change, "contract.yaml"),
                 content: "x"
               }),
               "openspec/templates/scr.md"
             )

      assert passed?(
               run_hooks(dir, product, "Write", %{
                 file_path: Path.join(change, "proposed/contract.yaml"),
                 content: "x"
               })
             )
    end
  end

  test "every script that names a hook event is registered in hooks.json" do
    registered = hooks() |> JSON.encode!()

    for script <- File.ls!(@scripts),
        String.ends_with?(script, ".sh"),
        script not in @unregistered,
        header =
          @scripts |> Path.join(script) |> File.read!() |> String.split("\n") |> Enum.at(1, ""),
        header =~ ~r/^# (PreToolUse|PostToolUse|SessionStart|Stop|SubagentStop|SubagentStart)\b/ do
      assert registered =~ "/scripts/#{script}",
             "#{script} names a hook event but hooks.json does not register it"
    end
  end
end
