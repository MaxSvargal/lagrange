defmodule KitTest.Examples.SeedTest do
  use ExUnit.Case, async: true
  import Axonn.TestKit.Seed

  test "seed! writes a row with every required attribute and runs no action" do
    note = seed!(KitTest.Note, title: "Pinned")

    assert note.title == "Pinned"
    assert is_boolean(note.pinned)
    assert Process.get({KitTest.Note, :creates}, 0) == 0
  end
end
