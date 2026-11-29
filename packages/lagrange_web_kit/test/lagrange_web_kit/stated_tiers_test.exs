defmodule LagrangeWebKit.StatedTiersTest do
  @moduledoc "`platform/FR-332/S1`: the page components products call are public."
  use ExUnit.Case, async: true

  @snapshot Path.expand("../../api.snapshot", __DIR__)

  defp tier(module) do
    {:docs_v1, _anno, _language, _format, _doc, metadata, _entries} = Code.fetch_docs(module)
    metadata[:tier]
  end

  @tag scenario: "platform/FR-332/S1"
  test "the layouts and the passkey offer are public and in the snapshot" do
    assert tier(LagrangeWeb.Layouts) == :public
    assert tier(LagrangeWeb.Live.PasskeyOffer) == :public

    rows = @snapshot |> File.read!() |> String.split("\n")
    assert "fun LagrangeWeb.Layouts.flash_group/1" in rows
    assert "fun LagrangeWeb.Live.PasskeyOffer.notice/1" in rows
  end
end
