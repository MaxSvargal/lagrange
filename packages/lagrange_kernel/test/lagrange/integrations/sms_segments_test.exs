defmodule Lagrange.Integrations.SmsSegmentsTest do
  @moduledoc "`platform/FR-294/S1`: an SMS's parts are counted as the network bills them."
  # protects: SMS part counting by GSM 03.38 and UCS-2
  use ExUnit.Case, async: true

  alias Lagrange.Integrations.Directions.Sms

  @tag scenario: "platform/FR-294/S1"
  test "GSM and UCS-2 boundaries" do
    gsm = fn count -> String.duplicate("a", count) end
    cyrillic = fn count -> String.duplicate("\u{0436}", count) end

    assert Enum.map(
             [gsm.(160), gsm.(161), gsm.(80) <> "€", cyrillic.(70), cyrillic.(71)],
             &Sms.segments/1
           ) == [1, 2, 1, 1, 2]
  end

  @tag subject: "Lagrange.Integrations.Directions.Sms.segments/1/extension-counts-two"
  test "an extension character counts two, so 159 characters and one € take two parts" do
    assert Sms.segments(String.duplicate("a", 159) <> "€") == 2
    assert Sms.segments(String.duplicate("a", 158) <> "€") == 1
    assert Sms.segments(String.duplicate("a", 306)) == 2
    assert Sms.segments(String.duplicate("a", 307)) == 3
  end

  @tag subject: "Lagrange.Integrations.Directions.Sms.segments/1/utf16-units"
  test "a character outside the basic plane counts two UTF-16 units" do
    assert Sms.segments(String.duplicate("\u{0436}", 68) <> "\u{1F600}") == 1
    assert Sms.segments(String.duplicate("\u{0436}", 69) <> "\u{1F600}") == 2
    assert Sms.segments(String.duplicate("\u{0436}", 134)) == 2
    assert Sms.segments(String.duplicate("\u{0436}", 135)) == 3
  end
end
