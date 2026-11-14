# protects: each repository row's watch drives its unit, and a checkout's own marketplace and its enabled plugins are installed, re-pointed and updated without failing the converge (deployment/FR-255/S1 to S3)
defmodule LagrangeHost.LoopHostPluginsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "plan" => "max_5x"}

  describe "LagrangeHost.LocalPlay.cmd/2/watch-unit" do
    @describetag subject: "LagrangeHost.LocalPlay.cmd/2/watch-unit"

    @unit "lagrange-loop-demo.service"
    @owner %{"name" => "dev1"}
    @watching [repos: [%{"name" => "demo", "branch" => "develop", "watch" => true}]]

    defp unit_file(dir) do
      path = Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}")
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "[Service]\n")
    end

    defp systemctl(dir, verb) do
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.count(&(&1 =~ ~r/^systemctl --user #{verb}\b/))
    end

    setup %{tmp_dir: dir} do
      seed_mirror(dir)
      unit_file(dir)
      :ok
    end

    test "watch enables and starts the unit once and a second converge leaves it", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable --now #{@unit}") == 1, out
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable --now") == 1, out
    end

    test "no watch stops and disables a unit that runs, and leaves a stopped one", %{tmp_dir: dir} do
      {_, 0} = converge(dir, @owner, @watching)
      {out, 0} = converge(dir, @owner)

      assert systemctl(dir, "disable --now #{@unit}") == 1, out

      {out, 0} = converge(dir, @owner)

      assert systemctl(dir, "disable --now") == 1, out
    end

    test "no unit written means nothing to enable", %{tmp_dir: dir} do
      File.rm!(Path.join(home(dir, "dev1"), ".config/systemd/user/#{@unit}"))

      {out, 0} = converge(dir, @owner, @watching)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a failed enable is named and does not fail the converge", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [unit_fails: true] ++ @watching)

      assert out =~ ~r/warning: the loop unit #{@unit} of dev1[^"]*Failed to connect to bus/s, out
    end

    test "a failed setup leaves the unit alone", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [mix_fails: true] ++ @watching)

      assert systemctl(dir, "enable") == 0, out
    end

    test "a check run changes no unit", %{tmp_dir: dir} do
      {out, 0} = converge(dir, @owner, [check: true] ++ @watching)

      assert systemctl(dir, "enable") == 0, out
      assert systemctl(dir, "disable") == 0, out
    end
  end

  @plugin_task ~r/TASK \[loop_host : The checkout's own marketplace[^\n]*\n(\w+):/

  describe "deployment/FR-255/S1" do
    @describetag scenario: "deployment/FR-255/S1"

    test "the checkout becomes the marketplace and its enabled plugin is installed once",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)

      {out, 0} = converge(dir, @accounts)

      assert Regex.run(@plugin_task, out) |> Enum.at(1) == "changed", out

      assert claude_calls(dir) == [
               "claude plugin marketplace add #{clone(dir, "dev1")}",
               "claude plugin install demo-plugin@demo-market"
             ]

      {out, 0} = converge(dir, @accounts)

      assert Regex.run(@plugin_task, out) |> Enum.at(1) == "ok", out
      assert length(claude_calls(dir)) == 2
    end

    test "a checkout with no marketplace runs no plugin command", %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)

      assert claude_calls(dir) == [], out
    end

    test "a check run changes no marketplace", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      seed_clone(dir, mirror)

      {out, 0} = converge(dir, @accounts, check: true)

      assert claude_calls(dir) == [], out
    end
  end

  describe "deployment/FR-255/S2" do
    @describetag scenario: "deployment/FR-255/S2"

    test "a marketplace known at another path is re-pointed and its plugin updated",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      plugins = Path.join(home(dir, "dev1"), ".claude/plugins")
      File.mkdir_p!(plugins)

      File.write!(
        Path.join(plugins, "known_marketplaces.json"),
        ~s({"demo-market": {"source": {"source": "directory", "path": "/old/place"}}})
      )

      File.write!(
        Path.join(plugins, "installed_plugins.json"),
        ~s({"plugins": {"demo-plugin@demo-market": [{"installPath": "/x"}]}})
      )

      {out, 0} = converge(dir, @accounts)

      assert claude_calls(dir) == [
               "claude plugin marketplace add #{clone(dir, "dev1")}",
               "claude plugin update demo-plugin@demo-market"
             ],
             out
    end
  end

  describe "deployment/FR-255/S2 advance" do
    @describetag scenario: "deployment/FR-255/S2"

    test "an installed plugin recorded at an older commit is updated once the checkout advances",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)
      {_, 0} = converge(dir, @accounts)
      installed = Path.join(home(dir, "dev1"), ".claude/plugins/installed_plugins.json")

      File.write!(
        installed,
        ~s({"plugins": {"demo-plugin@demo-market": [{"installPath": "/x", "gitCommitSha": "old"}]}})
      )

      {_, 0} = converge(dir, @accounts)

      assert List.last(claude_calls(dir)) == "claude plugin update demo-plugin@demo-market"
      assert length(claude_calls(dir)) == 3
    end
  end

  describe "deployment/FR-255/S3" do
    @describetag scenario: "deployment/FR-255/S3"

    test "a marketplace that cannot be added is named and does not fail the converge",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      publish_marketplace(dir, mirror)

      {out, 0} = converge(dir, @accounts, claude_fails: true)

      assert out =~ ~r/warning: the marketplace demo-market[^"]*marketplace refused: offline/s,
             out

      assert out =~ "the plugins of dev1's demo are not set up", out
      assert setups(dir) == 1
    end
  end
end
