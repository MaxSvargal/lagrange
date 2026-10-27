defmodule LagrangeWebKit.OriginTest do
  @moduledoc """
  `LagrangeWebKit.Origin.without_default_port/1` answers what the two private
  copies it replaced (`FrameEndpoint`, `GalleryEndpoint`) answered, for every
  origin those endpoints can produce. The copies' clauses are kept below as
  the reference.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- an origin drops only its own scheme's default port
  use ExUnitProperties

  alias LagrangeWebKit.Origin

  defmodule Endpoint do
    def url, do: "https://admin.axonn.test"
  end

  defp reference("https://" <> rest), do: "https://" <> String.replace_suffix(rest, ":443", "")
  defp reference("http://" <> rest), do: "http://" <> String.replace_suffix(rest, ":80", "")
  defp reference(other), do: other

  defp host do
    one_of([
      member_of(["localhost", "127.0.0.1", "[::1]"]),
      gen all(
            labels <-
              list_of(string(?a..?z, min_length: 1, max_length: 8), min_length: 1, max_length: 3)
          ) do
        Enum.join(labels, ".")
      end
    ])
  end

  defp port(scheme) do
    one_of([
      constant(""),
      constant(":" <> Integer.to_string(URI.default_port(scheme))),
      # The other scheme's default, which must be kept.
      member_of([":80", ":443"]),
      map(integer(1..65_535), &(":" <> Integer.to_string(&1)))
    ])
  end

  property "equals the removed private copies over generated origins" do
    check all(
            scheme <- member_of(["http", "https"]),
            host <- host(),
            port <- port(scheme)
          ) do
      origin = scheme <> "://" <> host <> port
      assert Origin.without_default_port(origin) == reference(origin)
    end
  end

  test "drops only its own scheme's default port" do
    assert Origin.without_default_port("https://a.test:443") == "https://a.test"
    assert Origin.without_default_port("http://a.test:80") == "http://a.test"
    assert Origin.without_default_port("https://a.test:80") == "https://a.test:80"
    assert Origin.without_default_port("http://a.test:443") == "http://a.test:443"
    assert Origin.without_default_port("https://[::1]:443") == "https://[::1]"
  end

  test "nil stays nil" do
    assert Origin.without_default_port(nil) == nil
  end

  describe "of_config/1" do
    test "prefers the URL port over the transport port" do
      assert Origin.of_config(url: [host: "axonn.test", port: 443], http: [port: 4000]) ==
               "http://axonn.test:443"
    end

    test "infers https from an https transport" do
      assert Origin.of_config(url: [host: "axonn.test"], https: [port: 443]) ==
               "https://axonn.test:443"
    end

    test "is nil without a host or without any port" do
      assert Origin.of_config(http: [port: 4002]) == nil
      assert Origin.of_config(url: [host: ""], http: [port: 4002]) == nil
      assert Origin.of_config(url: [host: "axonn.test"]) == nil
      assert Origin.of_config(nil) == nil
    end
  end

  describe "same_origin?/2" do
    test "accepts the endpoint's own origin, its default port and its case aside" do
      assert Origin.same_origin?(URI.parse("https://admin.axonn.test"), Endpoint)
      assert Origin.same_origin?(URI.parse("https://admin.axonn.test:443"), Endpoint)
      assert Origin.same_origin?(URI.parse("HTTPS://Admin.Axonn.Test"), Endpoint)
    end

    test "refuses another scheme, host or port, and an origin with no scheme" do
      refute Origin.same_origin?(URI.parse("http://admin.axonn.test"), Endpoint)
      refute Origin.same_origin?(URI.parse("https://axonn.test"), Endpoint)
      refute Origin.same_origin?(URI.parse("https://admin.axonn.test:8443"), Endpoint)
      refute Origin.same_origin?(URI.parse("admin.axonn.test"), Endpoint)
    end
  end
end
