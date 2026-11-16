# protects: a converge never writes the plugin records of an inherited CLAUDE_CONFIG_DIR, only those under the test's own homes; a converge right after a converge reports no change from the retire task (a static unit is not retired again), the plugin task (an update that moves nothing) and the sharing task (an entry the loop created is repaired, not counted) (deployment/FR-414/S1 to S3)
defmodule LagrangeHost.LoopHostNoChangeTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @owner %{"name" => "dev1", "lanes" => 3, "plan" => "max_5x"}

  defp status(out, task) do
    ~r/TASK \[loop_host : #{Regex.escape(task)}[^\n]*\n(\w+):/
    |> Regex.run(out)
    |> Enum.at(1)
  end

  describe "deployment/FR-414/S1" do
    @describetag scenario: "deployment/FR-414/S1"

    test "a retired account whose unit is static is not retired again", %{tmp_dir: dir} do
      seed_mirror(dir)
      File.mkdir_p!(Path.join(dir, "homes"))
      File.touch!(Path.join([dir, "homes", "static.dev2.lagrange-green.service"]))
      opts = [members: ~w(dev1 dev2), retired: ["dev2"]]

      {out, 0} = converge(dir, @owner, opts)

      assert status(out, "A retired loop account's units are disabled") == "ok", out
      refute File.read!(Path.join(dir, "log")) =~ ~r/systemctl --user (disable|stop)/
    end
  end

  describe "deployment/FR-414/S2" do
    @describetag scenario: "deployment/FR-414/S2"

    test "an update that leaves the record as it was is not a change", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      {_, 0} = converge(dir, @owner)

      File.write!(
        Path.join(home(dir, "dev1"), ".claude/plugins/installed_plugins.json"),
        ~s({"plugins": {"demo-plugin@demo-market": [{"installPath": "/x", "gitCommitSha": "old"}]}})
      )

      {out, 0} = converge(dir, @owner)

      assert List.last(claude_calls(dir)) == "claude plugin update demo-plugin@demo-market"
      assert status(out, "The checkout's own marketplace") == "ok", out
    end
  end

  describe "deployment/FR-414/S3" do
    @describetag scenario: "deployment/FR-414/S3"

    test "a read-only entry counts as shared, a missing owner bit is repaired and reported",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      opts = [claude: [%{"name" => "dev1"}, %{"user" => "dev2"}]]
      {_, 0} = converge(dir, @owner, opts)

      object = Path.join(clone(dir, "dev1"), "object")
      File.write!(object, "")
      File.chmod!(object, 0o444)
      File.chmod!(Path.dirname(object), 0o2775)

      {out, 0} = converge(dir, @owner, opts)

      assert Bitwise.band(File.stat!(object).mode, 0o777) == 0o444
      assert status(out, "The checkout's directory is shared") == "ok", out
      assert out =~ "changed=0", out

      loose = Path.join(clone(dir, "dev1"), "loose")
      File.write!(loose, "")
      File.chmod!(loose, 0o644)

      {out, 0} = converge(dir, @owner, opts)

      assert Bitwise.band(File.stat!(loose).mode, 0o777) == 0o664
      assert status(out, "The checkout's directory is shared") == "changed", out
    end
  end

  describe "the test case isolates the environment" do
    test "an inherited CLAUDE_CONFIG_DIR is neither read nor written", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      sentinel = Path.join(dir, "sentinel")
      File.mkdir_p!(Path.join(sentinel, "plugins"))
      records = Path.join(sentinel, "plugins/installed_plugins.json")
      File.write!(records, ~s({"version":2,"plugins":{}}\n))
      File.write!(Path.join(sentinel, "plugins/known_marketplaces.json"), "{}\n")
      before = File.read!(records)

      {out, 0} = converge(dir, @owner, env: [{"CLAUDE_CONFIG_DIR", sentinel}])

      assert claude_calls(dir) != [], out
      assert File.read!(records) == before
      assert File.read!(Path.join(sentinel, "plugins/known_marketplaces.json")) == "{}\n"

      assert File.ls!(Path.join(sentinel, "plugins")) |> Enum.sort() ==
               ~w(installed_plugins.json known_marketplaces.json)
    end
  end
end
