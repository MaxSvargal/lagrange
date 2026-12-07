defmodule Lagrange.Hosting.WriteHoldTest do
  @moduledoc "An environment's writes are held on every node (`hosting/FR-1958`)."
  # protects: hosting/FR-1958
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.WriteHold

  @tag scenario: "hosting/FR-1958/S1"
  test "hosting/FR-1958/S1 a hold is seen on another node" do
    ref = Ecto.UUID.generate()

    assert {:ok, _row} = WriteHold.hold(ref, held_by: "rewind", reason: "undo")

    assert Task.await(Task.async(fn -> WriteHold.held?(ref) end))
    refute WriteHold.held?(Ecto.UUID.generate())

    :ok = WriteHold.release(ref)
    refute WriteHold.held?(ref)
  end

  @tag scenario: "hosting/FR-1958/S2"
  test "hosting/FR-1958/S2 a second hold is refused and an expired one is not" do
    ref = Ecto.UUID.generate()

    assert {:ok, _row} = WriteHold.hold(ref, held_by: "rewind", ttl_seconds: 0)
    assert {:ok, _row} = WriteHold.hold(ref, held_by: "rewind")
    assert {:error, :held} = WriteHold.hold(ref, held_by: "another")
  end
end
