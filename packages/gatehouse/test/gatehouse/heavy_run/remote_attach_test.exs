defmodule Gatehouse.HeavyRun.RemoteAttachTest do
  # protects: testing/FR-1502, an attach outlives a dropped connection and exits with the run's own exit code, or a
  # code of its own when the run is lost
  # guards: Mix.Tasks.Gatehouse.Remote
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The seat's `ssh`: counts its calls, then prints and exits as the files `reply.N` and `reply.N.exit` say for its
  # Nth call, else `reply` and `reply.exit`.
  @ssh ~S"""
  #!/bin/sh
  n=$(($(cat "$STUB_DIR/calls" 2>/dev/null || echo 0) + 1))
  echo "$n" > "$STUB_DIR/calls"
  base="$STUB_DIR/reply"
  [ -f "$base.$n" ] && base="$base.$n"
  cat "$base"
  exit "$(cat "$base.exit" 2>/dev/null || echo 0)"
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)
    {_, 0} = System.cmd("git", ~w(init -q -b main), cd: dir)

    {_, 0} =
      System.cmd("git", ~w(-c user.name=t -c user.email=t@t commit -q --allow-empty -m base),
        cd: dir
      )

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [handback: [host: "loop@host", path: "/home/loop/demo", remote: "server"]]
    """)

    Config.put_scoped(:root, dir)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_DIR" => dir
    })

    :ok
  end

  defp answer(dir, n, text, status) do
    File.write!(Path.join(dir, "reply.#{n}"), text)
    File.write!(Path.join(dir, "reply.#{n}.exit"), "#{status}\n")
  end

  defp calls(dir), do: dir |> Path.join("calls") |> File.read!() |> String.trim()

  defp line(state), do: "lane-gate: run R1 of demo, gate prepush, tree abc, #{state}\n"

  defp attach do
    me = self()

    out =
      capture_io(fn ->
        status =
          try do
            Mix.Tasks.Gatehouse.Remote.run(["attach", "R1"])
            0
          catch
            :exit, {:shutdown, status} -> status
          end

        send(me, {:status, status})
      end)

    assert_received {:status, status}
    {out, status}
  end

  describe "testing/FR-1502/S2" do
    @describetag scenario: "testing/FR-1502/S2"

    test "an attach whose connection drops once reconnects and exits with the run's code", %{
      tmp_dir: dir
    } do
      answer(dir, 1, line("running") <> "first\n", 255)
      answer(dir, 2, line("running") <> "first\nsecond\n" <> line("exit 1"), 1)

      {out, status} = attach()

      assert status == 1, out
      assert calls(dir) == "2"
      assert out =~ "reconnect", out
      assert length(String.split(out, "first\n")) == 2, out
      assert out =~ "second\n", out
    end

    test "an attach to a lost run exits with a code of its own", %{tmp_dir: dir} do
      answer(dir, 1, line("running") <> "first\n" <> line("lost"), 75)

      {out, status} = attach()

      assert status == 69, out
      assert out =~ "R1", out
    end
  end
end
