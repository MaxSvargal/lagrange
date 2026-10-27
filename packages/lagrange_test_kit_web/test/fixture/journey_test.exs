defmodule Lagrange.TestKitWeb.Fixture.JourneyTest do
  use LagrangeWeb.Journey

  journey :signs_a_note_off do
    given run: {Lagrange.TestKitWeb.Fixture.SignOff, "minutes"}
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
