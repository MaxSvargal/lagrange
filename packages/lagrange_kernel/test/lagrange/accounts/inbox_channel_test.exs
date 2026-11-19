defmodule Lagrange.Accounts.InboxChannelTest do
  @moduledoc """
  `accounts/FR-087/S1` through the port: a release that declares `:in_app`
  keeps a member's notification as an inbox entry, with no linked address.
  """
  # protects: the in-app channel needs no messenger link
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Swoosh.Email, except: [from: 2]
  import Swoosh.TestAssertions

  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  defmodule InAppProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("In-app")
      currency(:usd)
    end

    notifications do
      subject(:report_failed, sender: Lagrange.Platform.Test.FixtureProduct.Sender)
      channel(:in_app, adapter: Lagrange.Accounts.Notification.InApp)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: InAppProduct)
    Declaration.load!()

    tenant = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)

    report = Ash.UUID.generate()

    Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
      user_id: member.id,
      tenant_id: tenant.id,
      subject: :report_failed,
      subject_ref: report,
      channel: :in_app,
      enabled: true
    })

    %{tenant: tenant, member: member, report: report}
  end

  @tag subject: "accounts/FR-087/S1/in-app-channel-keeps-the-entry"
  test "a declared in-app channel keeps the notification with no linked address", ctx do
    assert Notification.channels(ctx.member.id, ctx.tenant.id, :report_failed, ctx.report) ==
             [{:in_app, ctx.member.id}]

    email =
      new()
      |> Swoosh.Email.from(Mail.from_address())
      |> to(to_string(ctx.member.email))
      |> subject("Report failed")
      |> html_body("<p>Report failed.</p>")

    assert :ok =
             Channel.deliver(email, "report failed",
               recipient: %{
                 user_id: ctx.member.id,
                 tenant_id: ctx.tenant.id,
                 subject: :report_failed,
                 subject_ref: ctx.report
               },
               title: "Report failed",
               text: "The import stopped at row 12.",
               case: "report:#{ctx.report}",
               action: %{label: "Open report", path: "/reports/#{ctx.report}"}
             )

    assert [entry] = Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false)
    assert entry.user_id == ctx.member.id
    assert entry.subject == :report_failed
    assert entry.subject_ref == ctx.report
    assert entry.title == "Report failed"
    assert entry.body == "The import stopped at row 12."
    assert entry.case_key == "report:#{ctx.report}"
    assert entry.action["label"] == "Open report"
    assert entry.read_at == nil
    assert_no_email_sent()
  end
end
