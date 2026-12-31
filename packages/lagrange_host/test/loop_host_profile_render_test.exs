defmodule LagrangeHost.LoopHostProfileRenderTest do
  # protects: coding-loop/FR-523, the host profile the loop_host role writes
  # carries the row's `load_per_core` when it is a positive number, and leaves
  # the key out otherwise, so the loop keeps the repository's bound; and
  # coding-loop/FR-1918, it carries the row's `order` list when one is set; coding-loop/FR-10194, it records the row's `slots` as a comment status compares
  # protects: coding-loop/FR-1545, it carries `push:` from the account row and leaves the key out without one
  # guards: loop_host templates/host_profile.exs.j2
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  defp profile(dir, acct, over \\ nil, extra \\ %{}) do
    dest = Path.join(dir, "loop_host.exs")

    vars = %{
      "lagrange_acct" => Map.put(acct, "name", "dev1"),
      "lagrange_acct_uid" => 1000,
      "lagrange_acct_claude" => []
    }

    vars = if over, do: Map.put(vars, "lagrange_repo_profile", over), else: vars

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@loop_host, "templates/host_profile.exs.j2"),
          dest,
          "@" <> Path.join(@loop_host, "defaults/main.yml"),
          JSON.encode!(Map.merge(vars, extra))
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    {terms, _} = Code.eval_file(dest)
    terms
  end

  describe "coding-loop/FR-523/S2" do
    @describetag scenario: "coding-loop/FR-523/S2"

    test "the row's load_per_core reaches the host profile", %{tmp_dir: dir} do
      assert profile(dir, %{"load_per_core" => 6.0, "lanes" => 4})[:load_per_core] == 6.0
    end

    test "the row's answers reach the host profile", %{tmp_dir: dir} do
      assert profile(dir, %{"answers" => 6})[:answers] == 6
      refute Keyword.has_key?(profile(dir, %{}), :answers)
    end

    test "a row with no positive load_per_core leaves the key out", %{tmp_dir: dir} do
      for acct <- [%{}, %{"load_per_core" => nil}, %{"load_per_core" => 0}] do
        terms = profile(dir, acct)
        refute Keyword.has_key?(terms, :load_per_core), inspect({acct, terms})
        assert terms[:service] == :systemd
      end
    end
  end

  describe "coding-loop/FR-1918/S6" do
    @describetag scenario: "coding-loop/FR-1918/S6"

    test "the row's order reaches the host profile as a list of names", %{tmp_dir: dir} do
      assert profile(dir, %{"order" => ["resher", "lagrange"]})[:order] == ["resher", "lagrange"]

      for acct <- [%{}, %{"order" => []}] do
        refute Keyword.has_key?(profile(dir, acct), :order), inspect(acct)
      end
    end
  end

  describe "a row's own loop config" do
    test "the row's lane_reports reaches the host profile", %{tmp_dir: dir} do
      assert profile(dir, %{"lane_reports" => "~/reports"})[:lane_reports] == "~/reports"
      refute Keyword.has_key?(profile(dir, %{}), :lane_reports)
    end

    @tag scenario: "coding-loop/FR-12475/S3"
    test "the command that starts a lane reaches the host profile", %{tmp_dir: dir} do
      command = ["/usr/local/bin/laneq", "a b"]
      assert profile(dir, %{"lane_launch" => command})[:lane_launch] == command
      refute Keyword.has_key?(profile(dir, %{}), :lane_launch)
    end

    @tag scenario: "coding-loop/FR-12494/S4"
    test "the mode of the task gate reaches the host profile", %{tmp_dir: dir} do
      assert profile(dir, %{"task_gate" => "end"})[:task_gate] == :end
      refute Keyword.has_key?(profile(dir, %{}), :task_gate)
    end

    @tag scenario: "coding-loop/FR-12412/S1"
    test "the check-in's lane queue and mirrors reach the host profile", %{tmp_dir: dir} do
      bare = profile(dir, %{})
      refute Keyword.has_key?(bare, :lane_queue) or Keyword.has_key?(bare, :mirrors)

      terms =
        profile(dir, %{"lane_queue" => "~/queue.txt"}, nil, %{
          "lagrange_loop_repos" => [%{"name" => "shop"}, %{"name" => "till"}]
        })

      assert terms[:lane_queue] == "~/queue.txt"
      assert terms[:mirrors] == ["/srv/git/shop.git", "/srv/git/till.git"]
    end

    test "the row's keys go over the account's, the others stay", %{tmp_dir: dir} do
      terms = profile(dir, %{"slots" => 6, "lanes" => 4}, %{"slots" => 20})

      assert terms[:slots] == 20
      assert terms[:lanes] == 4
      assert File.read!(Path.join(dir, "loop_host.exs")) =~ ~r/^# inventory slots: 20$/m
    end
  end

  test "coding-loop/FR-1545 the account row says whether the host pushes",
       %{tmp_dir: dir} do
    mirrors = %{"lagrange_loop_repos" => [%{"name" => "shop"}]}

    assert profile(dir, %{"push" => true}, nil, mirrors)[:push] == true
    assert profile(dir, %{"push" => false}, nil, mirrors)[:push] == false
    refute Keyword.has_key?(profile(dir, %{}, nil, mirrors), :push)
  end

  describe "coding-loop/FR-10194/S1" do
    @describetag scenario: "coding-loop/FR-10194/S1"

    test "the profile records the row's slots beside the value it sets", %{tmp_dir: dir} do
      assert profile(dir, %{"slots" => 12})[:slots] == 12
      assert File.read!(Path.join(dir, "loop_host.exs")) =~ ~r/^# inventory slots: 12$/m
    end
  end
end
