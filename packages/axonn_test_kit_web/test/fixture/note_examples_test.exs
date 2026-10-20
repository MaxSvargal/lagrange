defmodule Axonn.TestKitWeb.Fixture.Note.CreateExamples do
  use Axonn.Examples, for: {Axonn.TestKitWeb.Fixture.Note, :create}, async: true

  example :titled do
    input(title: "Minutes")
    expect(%{title: "Minutes"})
  end

  example :untitled do
    input(title: nil)
    outcome({:invalid, :title})
  end
end
