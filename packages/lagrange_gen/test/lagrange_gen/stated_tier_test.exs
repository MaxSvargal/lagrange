defmodule LagrangeGen.StatedTierTest do
  @moduledoc "`platform/FR-332/S2`: the generator's dependency list is an extension point."
  use ExUnit.Case, async: true

  @snapshot Path.expand("../../api.snapshot", __DIR__)

  @tag scenario: "platform/FR-332/S2"
  test "LagrangeGen is an extension and its dependency list is in the snapshot" do
    {:docs_v1, _anno, _language, _format, _doc, metadata, _entries} = Code.fetch_docs(LagrangeGen)
    assert metadata[:tier] == :extension

    assert "fun LagrangeGen.dependencies/0" in (@snapshot |> File.read!() |> String.split("\n"))
  end
end
