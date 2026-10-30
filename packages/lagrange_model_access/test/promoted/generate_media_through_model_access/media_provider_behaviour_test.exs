defmodule Lagrange.Promoted.GenerateMediaThroughModelAccess.MediaProviderBehaviourTest do
  @moduledoc """
  Promoted out of the archived change generate-media-through-model-access.

  `model-access/FR-045/S1` -- the fake and every real provider pass the same
  behaviour cases, the real ones against recorded responses.
  `model-access/FR-045/S2` -- the media package compiles with no Axonn
  application on the path.
  """
  use ExUnit.Case, async: true

  @tag scenario: "model-access/FR-045/S1"
  test "the fake, Gemini and OpenAI, recorded, pass the same shared cases" do
    for script <- [
          LagrangeMedia.Scripts.Fake,
          LagrangeMedia.Scripts.Gemini,
          LagrangeMedia.Scripts.OpenAI
        ],
        name <- [:submit, :complete, :fail, :cancel, :webhook, :forged, :undeclared] do
      LagrangeMedia.ProviderCase.run(script, name)
    end
  end

  describe "model-access/FR-045/S2" do
    @describetag scenario: "model-access/FR-045/S2"

    test "the package depends on no Axonn package" do
      deps = Enum.map(Mix.Project.config()[:deps], &elem(&1, 0))

      assert Enum.filter(deps, &String.starts_with?(Atom.to_string(&1), "axonn")) == []
    end
  end
end
