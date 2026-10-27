# guards: design/FR-322, the webhook's raw body kept for its signature
defmodule LagrangePayments.BodyReaderTest do
  use ExUnit.Case, async: true

  import Plug.Test

  alias LagrangePayments.BodyReader

  @body ~s({"id":"evt_1"})

  defp read(path) do
    {:ok, @body, conn} = BodyReader.read_body(conn(:post, path, @body), [], "/webhooks/stripe")
    conn.assigns[:raw_body]
  end

  test "the webhook path keeps the raw body, with or without a trailing slash" do
    assert read("/webhooks/stripe") == @body
    assert read("/webhooks/stripe/") == @body
  end

  test "any other path keeps nothing" do
    assert read("/checkout") == nil
    assert read("/webhooks/stripe/other") == nil
  end

  test "a provider's notification path keeps the raw body" do
    paths = ["/webhooks/stripe", "/payments/*/webhook"]

    for path <- ["/payments/yookassa/webhook", "/payments/stripe/webhook", "/webhooks/stripe"] do
      {:ok, @body, conn} = BodyReader.read_body(conn(:post, path, @body), [], paths)
      assert conn.assigns[:raw_body] == @body
    end

    for path <- ["/payments/fake/abc", "/payments/webhook", "/payments/a/b/webhook"] do
      {:ok, @body, conn} = BodyReader.read_body(conn(:post, path, @body), [], paths)
      assert conn.assigns[:raw_body] == nil
    end
  end
end
