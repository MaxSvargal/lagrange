defmodule Gatehouse.HeavyRun.RemoteCancelTest do
  # protects: testing/FR-1502, a cancelled remote run stops every process of its heavy run, its ticket goes and its
  # seat is free for the next ticket
  # guards: Mix.Tasks.Gatehouse.Remote, priv/heavy_guard.pl
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.Config

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # A child in a process group of its own, as a BEAM's port programs are.
  defp escaped(context, name) do
    "perl -e 'setpgrp(0, 0); exec @ARGV' sleep 600 >/dev/null 2>&1 </dev/null & " <>
      "echo $! > #{Path.join(context.dir, "child-" <> name)}; " <> script(context, name)
  end

  defp child_pid(context, name),
    do: context.dir |> Path.join("child-" <> name) |> File.read!() |> String.trim()

  # The seat's `ssh`: records its arguments, prints STUB_REPLY and exits STUB_EXIT.
  @ssh ~S"""
  #!/bin/sh
  printf '%s\n' "$@" > "$STUB_ARGS"
  cat "$STUB_REPLY"
  exit "$(cat "$STUB_EXIT" 2>/dev/null || echo 0)"
  """

  defp remote(dir, args, reply, status) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)
    File.write!(Path.join(dir, "reply"), reply)
    File.write!(Path.join(dir, "exit"), "#{status}\n")

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [handback: [host: "loop@host", path: "/home/loop/demo", remote: "server"]]
    """)

    Config.put_scoped(:root, dir)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_ARGS" => Path.join(dir, "args"),
      "STUB_REPLY" => Path.join(dir, "reply"),
      "STUB_EXIT" => Path.join(dir, "exit")
    })

    me = self()

    out =
      capture_io(fn ->
        status =
          try do
            Mix.Tasks.Gatehouse.Remote.run(args)
            0
          catch
            :exit, {:shutdown, status} -> status
          end

        send(me, {:status, status})
      end)

    assert_received {:status, status}
    {out, status}
  end

  describe "testing/FR-1502/S1" do
    @describetag scenario: "testing/FR-1502/S1"

    test "a cancelled run leaves no process, its ticket goes and the next ticket is admitted", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      first = enqueue_script(context, escaped(context, "A"))
      _holder = assert_started("A")
      child = child_pid(context, "A")
      on_exit(fn -> kill(child) end)
      assert alive?(child)
      _second = enqueue(context, "B")
      refute_started()

      assert {_out, 0} = heavy(context, ["cancel", first])

      refute alive?(child), "the run's child #{child} is still alive"
      assert ticket(context, first)["ended_by"] == "cancel"
      {status, 0} = heavy(context, ["status"])
      refute status =~ first, status
      release(assert_started("B"))
    end

    test "the cancel goes to the run's seat and exits with its answer", %{tmp_dir: dir} do
      {out, 0} =
        remote(
          dir,
          ["cancel", "R1"],
          "lane-gate: run R1 of demo, gate prepush, tree t, exit 130\n",
          0
        )

      assert dir
             |> Path.join("args")
             |> File.read!()
             |> String.split("\n", trim: true)
             |> Enum.take(-4) ==
               ["lagrange-lane-gate", "demo", "cancel", "R1"]

      assert out =~ "exit 130", out

      {_out, 2} =
        remote(dir, ["cancel", "R2"], "lagrange-lane-gate: no run R2 of demo on this host\n", 2)
    end
  end
end
