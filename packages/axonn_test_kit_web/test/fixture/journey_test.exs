defmodule Axonn.TestKitWeb.Fixture.JourneyTest do
  use AxonnWeb.Journey

  journey :signs_a_note_off do
    given run: {Axonn.TestKitWeb.Fixture.SignOff, "minutes"}
    actor :member
    visit :run
    press :approve
    expect decided: :approve
  end

  journey :reads_the_notes do
    visit "/notes"
    expect shows: [part: "notes"]
  end
end
