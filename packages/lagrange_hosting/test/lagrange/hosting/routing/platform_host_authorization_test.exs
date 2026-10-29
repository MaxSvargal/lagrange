defmodule Lagrange.Hosting.Routing.PlatformHostAuthorizationTest do
  @moduledoc """
  Certificate authorization for the platform's own front door
  (`routing/FR-034`, serving `deployment/FR-012/S2`).

  ## Why this branch exists at all

  Every other hostname the `ask` gate answers for belongs to a tenant and is
  authorized by a row -- a `DomainRegistration`, or a tenant id parsed out of a
  frame hostname. The platform's own hostname has neither; without this branch
  the gate answers `:unregistered` (403), which aborts the handshake before the
  ACME exchange starts, and the front door cannot obtain a certificate.

  ## What is graded is the comparison's SUBJECT

  The gate is the abuse-facing surface, so the test that matters is not that
  the configured host is authorized -- it is that nothing else is, and that an
  unset configuration authorizes nothing. A comparison made against the request
  instead of against configuration would pass the first assertion and admit
  every domain on the internet.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.Routing.Pacing

  @platform_host "axonn.example"

  setup do
    previous = Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])

    with_config(:lagrange_hosting, [
      {Lagrange.Hosting.Routing, Keyword.merge(previous, platform_host: @platform_host)}
    ])

    Pacing.reset()

    :ok
  end

  defp put_platform_host(value) do
    with_config(:lagrange_hosting, [
      {Lagrange.Hosting.Routing,
       Keyword.merge(Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, []),
         platform_host: value
       )}
    ])
  end

  @tag scenario: "routing/FR-034/S1"
  test "the platform host is authorized without a registration, in any spelling a resolver accepts" do
    for spelling <- [@platform_host, "AXONN.EXAMPLE", "axonn.example."] do
      assert :authorized = Routing.authorize_hostname(spelling), spelling
    end
  end

  @tag scenario: "routing/FR-034/S2"
  test "no other hostname rides on the branch" do
    # A subdomain, a superdomain and a lookalike. Each of these would be
    # authorized by a `String.contains?` or an `ends_with?` written in place of
    # the equality, and each is a name the platform does not serve.
    assert :unregistered = Routing.authorize_hostname("evil.axonn.example")
    assert :unregistered = Routing.authorize_hostname("axonn.example.evil.test")
    assert :unregistered = Routing.authorize_hostname("axonn-example.test")
  end

  @tag scenario: "routing/FR-034/S3"
  test "an unconfigured platform host authorizes nothing" do
    for value <- [nil, "", :not_a_host] do
      put_platform_host(value)

      assert :unregistered = Routing.authorize_hostname(@platform_host),
             "platform_host: #{inspect(value)} authorized a hostname"
    end
  end

  describe "the gallery host (browse-the-template-gallery D6)" do
    defp put_base_domain(value) do
      with_config(:lagrange_hosting, [
        {Lagrange.Hosting.Routing,
         Keyword.merge(Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, []),
           base_domain: value
         )}
      ])
    end

    @tag subject: "Lagrange.Hosting.Routing/gallery-base-domain-authorized-without-registration"
    test "gallery.<base domain> is authorized without a registration" do
      put_base_domain("base.example")
      assert :authorized = Routing.authorize_hostname("gallery.base.example")
      assert :authorized = Routing.authorize_hostname("GALLERY.base.example.")
    end

    @tag subject: "Lagrange.Hosting.Routing/nothing-else-under-around-rides-branch"
    test "nothing else under or around it rides on the branch" do
      put_base_domain("base.example")
      assert :unregistered = Routing.authorize_hostname("x.gallery.base.example")
      assert :unregistered = Routing.authorize_hostname("gallery.base.example.evil.test")
      assert :unregistered = Routing.authorize_hostname("gallery-base.example")
    end

    @tag subject: "Lagrange.Hosting.Routing/base-domain-authorizes-gallery-host"
    test "no base domain authorizes no gallery host" do
      put_base_domain(nil)
      assert :unregistered = Routing.authorize_hostname("gallery.base.example")
    end

    @tag subject: "Lagrange.Hosting.Routing/gallery-reserved-label"
    test "gallery is a reserved label" do
      assert Lagrange.Hosting.Routing.Changes.NormalizeHostname.reserved_label?("gallery")
    end
  end

  describe "the admin host" do
    defp put_admin_host(value) do
      with_config(:lagrange_hosting, [
        {Lagrange.Hosting.Routing,
         Keyword.merge(Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, []),
           admin_host: value
         )}
      ])
    end

    @tag subject: "Lagrange.Hosting.Routing/configured-admin-host-authorized-without-registration"
    test "the configured admin host is authorized without a registration" do
      put_admin_host("admin.base.example")
      assert :authorized = Routing.authorize_hostname("admin.base.example")
      assert :authorized = Routing.authorize_hostname("ADMIN.base.example.")
    end

    @tag subject: "Lagrange.Hosting.Routing/nothing-else-under-around-rides-branch-2"
    test "nothing else under or around it rides on the branch" do
      put_admin_host("admin.base.example")
      assert :unregistered = Routing.authorize_hostname("x.admin.base.example")
      assert :unregistered = Routing.authorize_hostname("admin.base.example.evil.test")
      assert :unregistered = Routing.authorize_hostname("admin-base.example")
    end

    @tag subject: "Lagrange.Hosting.Routing/admin-host-authorizes-admin-name"
    test "no admin host authorizes no admin name" do
      put_admin_host(nil)
      assert :unregistered = Routing.authorize_hostname("admin.base.example")
    end

    @tag subject: "Lagrange.Hosting.Routing/admin-reserved-label"
    test "admin is a reserved label" do
      assert Lagrange.Hosting.Routing.Changes.NormalizeHostname.reserved_label?("admin")
    end
  end
end
