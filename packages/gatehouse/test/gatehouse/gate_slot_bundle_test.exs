defmodule Gatehouse.GateSlotBundleTest do
  @moduledoc """
  `testing/FR-1450`: the bundle a gate sends to the check host carries its
  commit whether or not the host's mirror already holds it. On 2026-11-21 the
  overload rerun of a failed step on a clean `HEAD` the mirror held died with
  "fatal: Refusing to create empty bundle.", since the base was the commit.
  """
  # protects: testing/FR-1450, a check host never asked because the commit's bundle over the mirror's base is empty
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

  @env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @env)
    String.trim(out)
  end

  # A lane with two commits; the mirror holds the first, or both with `pushed: :head`.
  defp lane(dir, pushed) do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)
    git(["remote", "add", "server", mirror], lane)

    for n <- 1..2 do
      File.write!(Path.join(lane, "file.txt"), "#{n}\n")
      git(~w(add file.txt), lane)
      git(["commit", "-q", "-m", "c#{n}"], lane)
      if n == 1 or pushed == :head, do: git(~w(push -q server main), lane)
    end

    %{lane: lane, mirror: mirror, head: git(~w(rev-parse HEAD), lane)}
  end

  # The bundle `Gatehouse.GateSlot.Offload` sends for HEAD, fetched into a
  # clone of the mirror as the host does: the commit it carries, or the error.
  defp sent(%{lane: lane, mirror: mirror}, dir) do
    script = """
    Code.require_file(#{inspect(@source)})
    alias Gatehouse.GateSlot.Offload
    {:ok, base} = Offload.base("server")
    {:ok, head} = System.cmd("git", ["rev-parse", "HEAD"]) |> then(fn {out, 0} -> {:ok, String.trim(out)} end)
    case Offload.bundle(base, head) do
      {:ok, file} -> IO.puts("BUNDLE " <> file)
      {:error, reason} -> IO.puts("ERROR " <> reason)
    end
    """

    {out, 0} = System.cmd("elixir", ["-e", script], cd: lane, env: @env, stderr_to_stdout: true)

    case Regex.run(~r/^(BUNDLE|ERROR) (.*)$/m, out, capture: :all_but_first) do
      ["BUNDLE", file] ->
        seat = Path.join(dir, "seat")
        git(["clone", "-q", "--no-checkout", mirror, seat], dir)
        [_sha, ref] = file |> then(&git(["bundle", "list-heads", &1], seat)) |> String.split()
        git(["fetch", "-q", file, "+#{ref}:refs/lane-gate/head"], seat)
        File.rm!(file)
        {:ok, git(~w(rev-parse refs/lane-gate/head), seat)}

      ["ERROR", reason] ->
        {:error, reason}

      nil ->
        flunk(out)
    end
  end

  describe "testing/FR-1450/S1" do
    @describetag scenario: "testing/FR-1450/S1"

    test "a commit the mirror already holds is sent", %{tmp_dir: dir} do
      lane = lane(dir, :head)
      assert sent(lane, dir) == {:ok, lane.head}
    end

    test "a commit ahead of the mirror is sent", %{tmp_dir: dir} do
      lane = lane(dir, :first)
      assert sent(lane, dir) == {:ok, lane.head}
    end
  end
end
