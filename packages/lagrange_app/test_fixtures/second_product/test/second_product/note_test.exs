defmodule SecondProduct.NoteTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Seed

  test "seeds a note with every required attribute filled" do
    note = seed!(SecondProduct.Note, %{pinned: false})

    assert note.title == "Sample"
    assert note.pinned == false
    assert note.body == nil
  end

  @tag :quarantine
  test "a flaky check waits in quarantine instead of retrying" do
    assert seed!(SecondProduct.Note, %{}).title == "Sample"
  end
end
