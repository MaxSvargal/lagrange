# protects: `lagrange-prepush` counts every active prepush unit against the seats whatever seat it records, starts that arrive together never run more units than the seats, a start lock left by a gone holder is taken over (deployment/FR-317/S1 to S3), and a start for a descendant cancels the running proof of its ancestor while a proof of main or of a commit that is not an ancestor keeps running (deployment/FR-318/S1 to S3)
defmodule LagrangeHost.LoopHostPrepushSupersedeTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostPrepushCase

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      %{}
    end)
  end

  describe "deployment/FR-317" do
    @describetag scenario: "deployment/FR-317"
    setup :ready

    test "S1 every active prepush unit counts against the seats, whatever seat it records",
         %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "active"),
        "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
      )

      {out, code} = helper(dir, ["develop"])

      assert code != 0, out
      assert out =~ "all 2 seats", out
      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run"))
    end

    test "S2 starts that arrive together never run more units than the seats",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      second = push_commit(dir, mirror, sha, "second")
      third = push_commit(dir, mirror, sha, "third")
      env = [{"STUB_REGISTER", "1"}, {"STUB_SLOW", "1"}]

      results =
        [{"develop", sha}, {"second", second}, {"third", third}]
        |> Task.async_stream(fn {branch, s} -> helper(dir, [branch, s], env) end,
          timeout: 60_000
        )
        |> Enum.map(fn {:ok, {_, code}} -> code end)

      assert Enum.count(results, &(&1 == 0)) == 2, inspect(results)
      starts = Enum.filter(log_lines(dir), &(&1 =~ "systemd-run unit="))
      assert length(starts) == 2, inspect(starts)
      active = dir |> Path.join("active") |> File.read!() |> String.split("\n", trim: true)
      assert length(active) == 2
    end

    test "S3 a start lock left by a holder that is gone is taken over", %{tmp_dir: dir} do
      lock = Path.join(logs(dir), ".start.lock.d")

      for pid <- [nil, "999999"] do
        File.rm_rf!(lock)
        File.mkdir_p!(lock)
        if pid, do: File.write!(Path.join(lock, "pid"), pid <> "\n")
        {_, 0} = System.cmd("touch", ["-t", "202001010000", lock])
        {out, code} = helper(dir, ["develop"])
        assert code == 0, out
        assert out =~ "unit lagrange-prepush-", out
        File.write!(Path.join(dir, "active"), "")
      end
    end
  end

  describe "deployment/FR-318" do
    @describetag scenario: "deployment/FR-318"
    setup :ready

    defp branch_run(dir, mirror, sha) do
      older = push_commit(dir, mirror, sha, "lane")
      {_, 0} = helper(dir, ["lane", older])
      File.rm!(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{String.slice(older, 0, 8)}\n")
      older
    end

    test "S1 a start for a descendant cancels the running proof of its ancestor",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = branch_run(dir, mirror, sha)
      newer = push_commit(dir, mirror, older, "lane")
      old_short = String.slice(older, 0, 8)
      new_short = String.slice(newer, 0, 8)

      {out, 0} = helper(dir, ["lane", newer])

      assert out =~ "unit lagrange-prepush-#{new_short}", out
      exit_file = Path.join(logs(dir), "prepush-#{old_short}.exit")
      assert exit_file |> File.read!() |> String.trim() == "130"

      assert File.read!(Path.join(logs(dir), "prepush-#{old_short}.log")) =~
               "superseded by #{new_short}"

      refute File.read!(Path.join(dir, "active")) =~ old_short
    end

    test "S2 a proof of main is never cancelled by a later start",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = push_commit(dir, mirror, sha, "main")
      {_, 0} = helper(dir, ["main", older])
      File.rm!(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{String.slice(older, 0, 8)}\n")
      newer = push_commit(dir, mirror, older, "main")

      {out, 0} = helper(dir, ["main", newer])

      assert out =~ "unit lagrange-prepush-#{String.slice(newer, 0, 8)}", out
      old_short = String.slice(older, 0, 8)
      refute File.exists?(Path.join(logs(dir), "prepush-#{old_short}.exit"))
      assert File.read!(Path.join(dir, "active")) =~ old_short
    end

    test "S3 a proof that is not an ancestor is left running",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      older = branch_run(dir, mirror, sha)
      sibling = push_commit(dir, mirror, sha, "lane")

      # The sibling start is refused (deployment/FR-393/S1); only --supersede cancels the run.
      {out, 2} = helper(dir, ["lane", sibling])
      assert out =~ "--supersede", out

      refute File.exists?(Path.join(logs(dir), "prepush-#{String.slice(older, 0, 8)}.exit"))
    end
  end
end
