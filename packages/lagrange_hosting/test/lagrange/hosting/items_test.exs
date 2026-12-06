defmodule Lagrange.Hosting.ItemsTest do
  @moduledoc "`platform/FR-344`: `mail` and `sms` are catalog items."
  use ExUnit.Case, async: true

  @tag scenario: "platform/FR-344/S1"
  test "the catalog lists both items as integrations" do
    for item <- ~w(mail sms) do
      text = File.read!(Application.app_dir(:lagrange_hosting, "priv/items/#{item}/item.yaml"))

      assert text =~ ~r/^kind: integration$/m
    end
  end
end
