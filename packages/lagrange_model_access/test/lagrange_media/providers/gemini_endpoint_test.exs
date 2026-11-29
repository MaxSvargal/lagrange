defmodule LagrangeMedia.Providers.GeminiEndpointTest do
  @moduledoc """
  `model-access/FR-036/S3`: one module names the image provider's host. The
  `gemini_host` row of `ops/declared_rules.exs` checks the tree on every gate
  (`testing/FR-1625`); this test proves the row over fixture files.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.join(Path.expand("../../../../..", __DIR__), "ops/declared_rules.exs")
  @gemini "packages/lagrange_model_access/lib/lagrange_media/providers/gemini.ex"
  @host "generativelanguage.googleapis.com"

  defp found(dir, files) do
    for {rel, body} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    for f <- Declared.findings(dir, @rows, :gemini_host), do: f.file
  end

  describe "model-access/FR-036/S3" do
    @describetag scenario: "model-access/FR-036/S3"

    @tag subject: "model-access/FR-036/S3"
    test "only the Gemini provider's source names the provider's host", %{tmp_dir: dir} do
      assert found(dir, %{@gemini => "@host \"#{@host}\"\n"}) == []

      assert found(dir, %{"packages/lagrange_site/priv/fetch.exs" => "\"https://#{@host}\"\n"}) ==
               ["packages/lagrange_site/priv/fetch.exs"]

      File.write!(Path.join(dir, @gemini), "@host nil\n")
      assert @gemini in found(dir, %{})
    end
  end
end
