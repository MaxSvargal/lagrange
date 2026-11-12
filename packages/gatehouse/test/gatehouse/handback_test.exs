defmodule Gatehouse.HandbackTest do
  @moduledoc """
  `mix gatehouse.handback` with a loop host (`testing/FR-1210`,
  `testing/FR-1211`): with `handback: [host:]` in `.gatehouse.exs` the
  workstation runs only the fast checks, which take no heavy-run slot, and
  the heavy tiers run on the host through `lagrange-prepush`; with no host
  it runs the whole prepush gate locally as before. The local command and
  every host command run through seams, so no ssh and no gate run here.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1210

  alias Gatehouse.Handback

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @host "dev@host"
  @path "/srv/prepush"

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(Path.join(main, "lib"))
    File.write!(Path.join(main, ".gitignore"), "_build/\ndeps\n")
    File.write!(Path.join(main, "lib/a.ex"), "defmodule A, do: nil\n")
    git!(main, ["init", "-q", "-b", "main"])
    git!(main, ["config", "user.name", "t"])
    git!(main, ["config", "user.email", "t@t"])
    record!(main, "base")

    lane = Path.join(dir, "lane")
    git!(main, ["worktree", "add", "-q", "-b", "lane", lane])
    File.write!(Path.join(lane, "lib/b.ex"), "defmodule B, do: nil\n")
    record!(lane, "lane work")

    {:ok, main: main, lane: lane}
  end

  defp configure!(lane) do
    File.write!(
      Path.join(lane, ".gatehouse.exs"),
      inspect(handback: [host: @host, path: @path, remote: "server"])
    )

    record!(lane, "name the loop host")
    git!(lane, ["rev-parse", "HEAD"])
  end

  defp record!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-qm", message])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  # A local run that passes, reporting each argv it was given.
  defp local(test) do
    fn argv, _dir, _env ->
      send(test, {:local, argv})
      {"", 0}
    end
  end

  defp refused(test) do
    fn command, args ->
      send(test, {:host, command, args})
      {"ssh: connect to host host port 22: Connection refused\n", 255}
    end
  end

  defp infos do
    receive do
      {:mix_shell, :info, [line]} -> [line | infos()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1210/S1"
  test "testing/FR-1210/S1 with a loop host the workstation runs only the fast checks", ctx do
    configure!(ctx.lane)

    Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert_received {:local, argv}
    # `Gatehouse.Gates.main/3` takes the heavy-run slot for `prepush` alone,
    # and only the prepush gate holds the canary.
    assert argv == ["mix", "gatehouse.run", "precommit", "--all", "--json"]
    refute Enum.any?(argv, &(&1 =~ ~r/prepush|canary/))
    refute_received {:local, _}

    assert Enum.any?(infos(), &(&1 =~ "heavy tiers left to #{@host}: test.affected"))
  end

  @tag scenario: "testing/FR-1210/S2"
  test "testing/FR-1210/S2 with no loop host the whole prepush gate runs locally", ctx do
    assert {:ok, verdict} =
             Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert_received {:local, ["mix", "gatehouse.run", "prepush", "--json"]}
    refute_received {:host, _, _}
    assert verdict["status"] == "ok"
    assert Enum.any?(infos(), &(&1 =~ "no loop host in .gatehouse.exs"))
  end
end
