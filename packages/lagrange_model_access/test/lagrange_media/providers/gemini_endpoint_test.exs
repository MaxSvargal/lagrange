defmodule LagrangeMedia.Providers.GeminiEndpointTest do
  @moduledoc "`model-access/FR-036/S3`: one module names the image provider's host."
  use ExUnit.Case, async: true

  @packages Path.expand("../../../..", __DIR__)
  @host "generativelanguage.googleapis.com"

  describe "model-access/FR-036/S3" do
    @describetag scenario: "model-access/FR-036/S3"

    @tag subject: "model-access/FR-036/S3"
    test "only the Gemini provider's source names the provider's host" do
      naming =
        for file <- Path.wildcard(Path.join(@packages, "*/{lib,priv}/**/*.{ex,exs}")),
            File.read!(file) =~ @host,
            do: Path.relative_to(file, @packages)

      assert naming == ["lagrange_model_access/lib/lagrange_media/providers/gemini.ex"]
    end
  end
end
