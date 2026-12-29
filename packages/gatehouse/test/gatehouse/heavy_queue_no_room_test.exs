# protects: a queued run whose command finds no room of its own gives its heavy seat back, keeps its place before later runs of that command, and starts once there is room (deployment/FR-361/S1)
defmodule Gatehouse.HeavyQueueNoRoomTest do
  use ExUnit.Case, async: true

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # Runs `name` once the file `room` exists; until then each ask is told to the test as `NAME-asked`.
  defp needs_room(context, name) do
    """
    if [ ! -e room ]; then
      echo "every room is taken" > "$GATEHOUSE_HEAVY_NO_ROOM"
      exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo #{name}-asked >&3; exit 75
    fi
    #{script(context, name)}
    """
  end

  defp started_past_asks(name, ask) do
    assert_receive {:tcp, socket, line}, 170_000
    if line == ask <> "\n", do: started_past_asks(name, ask), else: started(socket, line, name)
  end

  defp started(socket, line, name) do
    assert line == name <> "\n"
    socket
  end

  @tag scenario: "deployment/FR-361/S1"
  test "a run without room holds no seat, and later runs of its command stay behind it",
       %{tmp_dir: dir} do
    context = queue(dir)
    p = enqueue_script(context, needs_room(context, "P"))
    assert_started("P-asked")
    q = enqueue_script(context, script(context, "Q"))

    {_, 0} = heavy(context, ["enqueue", "--", "/usr/bin/env", "bash", "-c", script(context, "S")])
    other = started_past_asks("S", "P-asked")

    assert %{"state" => "queued", "waiting" => waiting} = ticket(context, p)
    assert waiting =~ ~r/every room is taken|seats held/
    assert ticket(context, q)["state"] == "queued"

    File.write!(Path.join(dir, "room"), "")
    release(other)
    "P" |> started_past_asks("P-asked") |> release()
    "Q" |> assert_started() |> release()
    assert {_, 0} = heavy(context, ["wait", p])
  end
end
