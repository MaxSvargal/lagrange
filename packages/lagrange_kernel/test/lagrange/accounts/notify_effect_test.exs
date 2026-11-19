defmodule Lagrange.Accounts.NotifyEffectTest do
  @moduledoc """
  `accounts/FR-091/S1` to `S3`: a product notifies by declaring a subject, a
  channel and the `Notify` effect, writing only a renderer; a rolled-back
  action notifies nobody; a sender written before is unchanged.
  """
  # protects: a declared notification reaches each recipient once its action commits
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Accounts.Workers.NotifyMembershipWorker
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects.Testing

  defmodule ReportFailed do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Sender

    # The language the platform put the render in shows in the title.
    @impl true
    def render(_user, %{name: name}),
      do: %{title: "#{Locale.current()}: report #{name} failed", case: "report:#{name}"}
  end

  defmodule Report do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Accounts.NotifyEffectTest.Reports,
      fragments: [Lagrange.Resource.PlatformRepo],
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

    postgres do
      table("tenant_notes")
    end

    tenant_isolation do
      isolated?(:by_check)
      reason("attribute multitenancy filters every read to the scope's tenant")
    end

    tenant_content do
      key(:tenant_id)
      kept("a test view of `tenant_notes`; `TenantNote` declares the table's removal")
    end

    effects do
      effect(:notify_report_failed,
        on: [:fail],
        run: Lagrange.Accounts.Notification.Notify,
        payload: &%{subject: :report_failed, subject_ref: &1.id, name: &1.body}
      )
    end

    attributes do
      uuid_v7_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:body, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:body]])

      update :fail do
        accept([:body])
      end
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end
  end

  defmodule Reports do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Lagrange.Accounts.NotifyEffectTest.Report)
    end
  end

  defmodule ReportsProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Reports")
      currency(:usd)
    end

    notifications do
      subject(:report_failed, sender: Lagrange.Accounts.NotifyEffectTest.ReportFailed)
      channel(:in_app, adapter: Lagrange.Accounts.Notification.InApp)
    end

    locales do
      locale(:ru, name: "Russian", english: "Russian")
    end
  end

  setup do
    on_exit(fn -> Lagrange.Product.Declaration.load!() end)
    with_config(:lagrange_kernel, product: ReportsProduct)
    Lagrange.Product.Declaration.load!()

    tenant = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)

    member =
      member
      |> Ash.Changeset.for_update(:change_locale, %{locale: :ru})
      |> Ash.update!(authorize?: false)

    report =
      Report
      |> Ash.Changeset.for_create(:create, %{body: "q3"}, tenant: tenant.id)
      |> Ash.create!(authorize?: false)

    for channel <- [:email, :in_app] do
      Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
        user_id: member.id,
        tenant_id: tenant.id,
        subject: :report_failed,
        subject_ref: report.id,
        channel: channel,
        enabled: true
      })
    end

    %{tenant: tenant, member: member, report: report}
  end

  defp fail(report, opts \\ []) do
    report
    |> Ash.Changeset.for_update(:fail, %{body: "q3"})
    |> Ash.update!([authorize?: false] ++ opts)
  end

  @tag scenario: "accounts/FR-091/S1"
  test "a declared effect and a renderer give the member the mail and the entry in their language",
       ctx do
    fail(ctx.report)
    refute_received {:email, _}

    Testing.run_effects()

    assert_received {:email, mail}
    assert mail.to == [{"", to_string(ctx.member.email)}]
    assert mail.subject == "ru: report q3 failed"
    refute_received {:email, _}

    assert [entry] = Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false)
    assert entry.user_id == ctx.member.id
    assert entry.title == "ru: report q3 failed"
    assert entry.case_key == "report:q3"
  end

  @tag scenario: "accounts/FR-091/S2"
  test "a rolled-back action notifies nobody", ctx do
    assert {:error, :undone} =
             TestRepo.transaction(fn ->
               fail(ctx.report, return_notifications?: true)
               TestRepo.rollback(:undone)
             end)

    Testing.run_effects()

    refute_received {:email, _}
    assert Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false) == []
  end

  @tag scenario: "accounts/FR-091/S3"
  test "the member-joined sender mails the members who asked the same mail as before", ctx do
    {asker, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(asker, ctx.tenant)

    Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
      user_id: asker.id,
      tenant_id: ctx.tenant.id,
      subject: :member_joined,
      channel: :email,
      enabled: true
    })

    {joined, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(joined, ctx.tenant)
    joined_email = to_string(joined.email)
    flush_mail()

    :ok =
      NotifyMembershipWorker.perform(%Oban.Job{
        args: %{"tenant_id" => ctx.tenant.id, "user_id" => joined.id}
      })

    assert_received {:email, mail}
    refute_received {:email, _}
    assert mail.to == [{"", to_string(asker.email)}]
    assert mail.subject == "#{joined_email} joined #{Mail.organization_name(ctx.tenant.id)}"
    assert mail.html_body =~ "<strong>#{joined_email}</strong> accepted an invitation"
    assert Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false) == []
  end

  defp flush_mail do
    receive do
      {:email, _mail} -> flush_mail()
    after
      0 -> :ok
    end
  end
end
