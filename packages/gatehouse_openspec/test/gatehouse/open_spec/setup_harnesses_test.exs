defmodule Gatehouse.OpenSpec.SetupHarnessesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.SetupHarnesses

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp checkout(tmp) do
    {_out, 0} = System.cmd("git", ["init", "--quiet", "-b", "main", tmp])
    tmp
  end

  # A `claude` that keeps what it installed, the way the real CLI does, in
  # `.claude/settings.local.json` of the checkout.
  defp claude(root, calls) do
    fn exe, args ->
      send(calls, {:called, exe, args})
      settings = Path.join(root, ".claude/settings.local.json")
      installed = File.exists?(settings) and File.read!(settings) =~ "gatehouse-openspec"

      case {exe, args} do
        {"claude", ["plugin", "list"]} ->
          {if(installed, do: "gatehouse-openspec@gatehouse  enabled", else: "No plugins"), 0}

        {"claude", ["plugin", "marketplace", "list"]} ->
          {"", 0}

        {"claude", ["plugin", "install", plugin, "--scope", "local"]} ->
          File.mkdir_p!(Path.dirname(settings))
          File.write!(settings, ~s({"enabledPlugins": {"#{plugin}": true}}))
          {"installed", 0}

        {_exe, _args} ->
          {"", 0}
      end
    end
  end

  describe "Claude Code on PATH" do
    @describetag scenario: "coding-loop/FR-759/S1"

    test "gets the plugin at local scope, and git sees no change", %{tmp_dir: tmp} do
      root = checkout(tmp)

      opts = [
        env: %{},
        find: fn exe -> if exe == "claude", do: "/bin/claude" end,
        cmd: claude(root, self()),
        root: root,
        marketplace: "./deps/lagrange"
      ]

      assert [{"claude", :done, _}, {"codex", :skipped, "codex is not on PATH"}] =
               SetupHarnesses.run(opts)

      assert_received {:called, "claude",
                       ["plugin", "marketplace", "add", "./deps/lagrange", "--scope", "local"]}

      assert_received {:called, "claude",
                       ["plugin", "install", "gatehouse-openspec@gatehouse", "--scope", "local"]}

      assert {"", 0} =
               System.cmd("git", ["-C", root, "status", "--porcelain"],
                 env: [
                   {"GIT_CONFIG_GLOBAL", "/dev/null"},
                   {"GIT_CONFIG_NOSYSTEM", "1"},
                   {"XDG_CONFIG_HOME", tmp}
                 ]
               )

      assert [{"claude", :ok, _}, _codex] = SetupHarnesses.run(opts)
    end
  end

  describe "LAGRANGE_SETUP_HARNESSES=none" do
    @describetag scenario: "coding-loop/FR-759/S2"

    test "installs nothing and reports the step skipped", %{tmp_dir: tmp} do
      root = checkout(tmp)

      results =
        SetupHarnesses.run(
          env: %{"LAGRANGE_SETUP_HARNESSES" => "none"},
          find: &"/bin/#{&1}",
          cmd: claude(root, self()),
          root: root
        )

      assert results == [{"harnesses", :skipped, "LAGRANGE_SETUP_HARNESSES=none"}]
      refute_received {:called, _exe, _args}
    end
  end
end
