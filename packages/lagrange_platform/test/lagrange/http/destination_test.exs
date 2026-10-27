defmodule Lagrange.Http.DestinationTest do
  @moduledoc """
  The destination policy's address-class guard, exercised by attempting every class it refuses.

  ## ⚠️ Every case here attempts the address

  None of them observes that no request was made.
  `Lagrange.Engine.Roles.Base`'s moduledoc records why: observing absence passes
  against an implementation with no guard at all, because in the normal flow
  nothing tries.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Http.Destination

  # The resolver the test controls, so a sealed CI host can still make a name
  # answer with a loopback address. A guard that could only be graded against
  # the real internet could not be graded at all.
  defp resolving_to(addresses) do
    [resolver: fn _host -> {:ok, List.wrap(addresses)} end]
  end

  describe "the classes a fetch may not reach" do
    # One case per class, and the table is the assertion: a class that stops
    # being refused stops appearing here.
    @refused [
      {:loopback, {127, 0, 0, 1}},
      {:private, {10, 0, 0, 7}},
      {:private, {172, 16, 4, 1}},
      {:private, {192, 168, 1, 1}},
      {:link_local, {169, 254, 169, 254}},
      {:carrier_grade_nat, {100, 64, 0, 1}},
      {:multicast, {224, 0, 0, 1}},
      {:unspecified, {0, 0, 0, 0}},
      {:broadcast, {255, 255, 255, 255}},
      {:reserved, {240, 0, 0, 1}},
      {:loopback, {0, 0, 0, 0, 0, 0, 0, 1}},
      {:unspecified, {0, 0, 0, 0, 0, 0, 0, 0}},
      {:link_local, {0xFE80, 0, 0, 0, 0, 0, 0, 1}},
      {:unique_local, {0xFD00, 0, 0, 0, 0, 0, 0, 1}},
      {:multicast, {0xFF02, 0, 0, 0, 0, 0, 0, 1}},
      {:reserved, {198, 51, 100, 7}},
      {:reserved, {203, 0, 113, 7}},
      {:reserved, {198, 18, 0, 1}},
      {:reserved, {192, 88, 99, 1}},
      {:reserved, {0x2001, 0x0DB8, 0, 0, 0, 0, 0, 1}},
      {:ipv4_embedded, {0x0064, 0xFF9B, 0, 0, 0, 0, 0xA9FE, 0xA9FE}},
      {:ipv4_embedded, {0x2002, 0x7F00, 0x0001, 0, 0, 0, 0, 0}},
      {:ipv4_embedded, {0x2001, 0x0000, 0x4136, 0xE378, 0x8000, 0x63BF, 0x3FFF, 0xFDD2}},
      {:ipv4_embedded, {0, 0, 0, 0, 0, 0, 0x7F00, 0x0001}}
    ]

    for {class, address} <- @refused do
      @tag subject:
             "Lagrange.Http.Destination.resolve/2/at-refused-refusal-names-class/#{class}/#{:inet.ntoa(address)}"
      test "🔒 #{class} at #{:inet.ntoa(address)} is refused, and the refusal names the class" do
        address = unquote(Macro.escape(address))

        assert {:error, refusal} =
                 Destination.resolve("https://reference.test/doc", resolving_to(address))

        assert refusal.kind == :address_refused
        assert refusal.class == unquote(class)
        assert refusal.address == to_string(:inet.ntoa(address))
      end
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/ipv4-mapped-loopback-refused-loopback"
    test "🔒 an IPv4-mapped loopback is refused as loopback, not approved as a v6 address" do
      assert {:error, %{class: :loopback}} =
               Destination.resolve(
                 "https://reference.test/doc",
                 resolving_to([{0, 0, 0, 0, 0, 0xFFFF, 0x7F00, 0x0001}])
               )
    end

    # ⚠️ The mapped form above was guarded from the start; these four were not,
    # and each classified `nil` until 2026-09-15. They are listed by name as
    # well as in the table because what the table grades is the set of class
    # names, and a missing RANGE adds no name -- `64:ff9b::a9fe:a9fe` is the
    # cloud metadata endpoint and needed no vocabulary nobody had.
    for {label, address} <- [
          {"NAT64 well-known prefix reaching the metadata endpoint",
           {0x0064, 0xFF9B, 0, 0, 0, 0, 0xA9FE, 0xA9FE}},
          {"6to4 carrying loopback", {0x2002, 0x7F00, 0x0001, 0, 0, 0, 0, 0}},
          {"Teredo", {0x2001, 0x0000, 0x4136, 0xE378, 0x8000, 0x63BF, 0x3FFF, 0xFDD2}},
          {"the deprecated IPv4-compatible form carrying loopback",
           {0, 0, 0, 0, 0, 0, 0x7F00, 0x0001}}
        ] do
      @tag subject: "Lagrange.Http.Destination.resolve/2/refused-embedded-v4-address/#{label}"
      test "🔒 #{label} is refused as an embedded v4 address" do
        assert {:error, %{class: :ipv4_embedded}} =
                 Destination.resolve(
                   "https://reference.test/doc",
                   resolving_to([unquote(Macro.escape(address))])
                 )
      end
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/2001-16-outside-teredo-ordinary"
    test "🔒 2001::/16 outside Teredo is ordinary global unicast and is allowed" do
      assert {:ok, _destination} =
               Destination.resolve(
                 "https://reference.test/doc",
                 resolving_to([{0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}])
               )
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/name-answering-publicly-privately-refused"
    test "🔒 a name answering publicly and privately is refused on the private answer" do
      assert {:error, %{class: :private}} =
               Destination.resolve(
                 "https://reference.test/doc",
                 resolving_to([{93, 184, 216, 34}, {10, 0, 0, 7}])
               )
    end

    @tag subject: "Lagrange.Http.Destination.refused_classes/0"
    test "every class the module names is exercised above" do
      assert Enum.sort(Enum.uniq(Enum.map(@refused, &elem(&1, 0)))) ==
               Enum.sort(Destination.refused_classes())
    end
  end

  describe "what is allowed through" do
    @tag subject: "Lagrange.Http.Destination.resolve/2/public-address-resolves-address-not"
    test "a public address resolves to the address, not to the name", ctx do
      _ = ctx

      assert {:ok, destination} =
               Destination.resolve(
                 "https://reference.test/doc",
                 resolving_to({93, 184, 216, 34})
               )

      assert destination.address == {93, 184, 216, 34},
             """
             D3 step 3: the caller connects to the resolved address and sends
             the name only as `Host:` and SNI. Handing an HTTP client the name
             would approve one thing and connect to another, which is the
             rebinding window this returns an address to close.
             """

      assert destination.host == "reference.test"
      assert destination.scheme == :https
      assert destination.port == 443
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/http-keeps-own-default-port"
    test "http keeps its own default port" do
      assert {:ok, %{scheme: :http, port: 80}} =
               Destination.resolve("http://reference.test/doc", resolving_to({93, 184, 216, 34}))
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/explicit-web-port-survives"
    test "an explicit web port survives" do
      assert {:ok, %{port: 443}} =
               Destination.resolve(
                 "https://reference.test:443/x",
                 resolving_to({93, 184, 216, 34})
               )

      assert {:ok, %{port: 80}} =
               Destination.resolve("http://reference.test:80/x", resolving_to({93, 184, 216, 34}))
    end

    # ⚠️ `:8443` is a real self-hosted https convention and is refused anyway.
    # Nothing this feature fetches is chosen by an operator, so widening the
    # port set widens what discovery and a `Location:` header can reach.
    @tag subject: "Lagrange.Http.Destination.resolve/2/port-outside-80-443-refused"
    test "🔒 a port outside 80 and 443 is refused by number, on an otherwise allowed address" do
      for port <- [22, 8443, 6379, 25] do
        assert {:error, %{kind: :port_refused, port: ^port}} =
                 Destination.resolve(
                   "https://reference.test:#{port}/x",
                   resolving_to({93, 184, 216, 34})
                 )
      end
    end
  end

  describe "what never reaches a resolver at all" do
    @tag subject: "Lagrange.Http.Destination.resolve/2/scheme-outside-http-https-refused"
    test "🔒 a scheme outside http and https is refused by name" do
      for scheme <- ~w(file gopher ftp data javascript) do
        assert {:error, %{kind: :scheme_refused, scheme: ^scheme}} =
                 Destination.resolve(
                   "#{scheme}://reference.test/x",
                   resolving_to({93, 184, 216, 34})
                 )
      end
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/url-no-host-refused-unparseable"
    test "a url with no host is refused as unparseable" do
      assert {:error, %{kind: :url_unparseable}} =
               Destination.resolve("not a url", resolving_to({93, 184, 216, 34}))
    end

    @tag subject: "Lagrange.Http.Destination.resolve/2/name-does-not-resolve-refused"
    test "a name that does not resolve is refused as unresolvable, not as an address" do
      assert {:error, %{kind: :host_unresolvable, host: "reference.test"}} =
               Destination.resolve("https://reference.test/x",
                 resolver: fn _ -> {:error, :nxdomain} end
               )
    end
  end
end
