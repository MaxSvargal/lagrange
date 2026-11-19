defmodule Lagrange.Accounts.InboxEntryTest do
  @moduledoc """
  `accounts/FR-087/S1` to `S3`: an in-app notification is kept as one unread
  entry, the same case updates its entry and marks it unread, and a release
  without `:in_app` writes no entry.
  """
  # protects: one unread inbox entry per person, subject and case
  use Lagrange.Platform.DataCase, async: true

  import Swoosh.Email, except: [from: 2]
  import Swoosh.TestAssertions

  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)
    %{tenant: tenant, member: member, report: Ash.UUID.generate()}
  end

  defp keep(ctx, attrs) do
    InboxEntry
    |> Ash.Changeset.for_create(
      :keep,
      Map.merge(
        %{user_id: ctx.member.id, subject: :report_failed, subject_ref: ctx.report},
        attrs
      ),
      tenant: ctx.tenant.id,
      authorize?: false
    )
    |> Ash.create!()
  end

  defp entries(ctx), do: Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false)

  @tag scenario: "accounts/FR-087/S1"
  test "a first notification adds an unread entry", ctx do
    keep(ctx, %{title: "Report failed", body: "The import stopped at row 12."})

    assert [entry] = entries(ctx)
    assert entry.user_id == ctx.member.id
    assert entry.subject == :report_failed
    assert entry.subject_ref == ctx.report
    assert entry.title == "Report failed"
    assert entry.body == "The import stopped at row 12."
    assert entry.read_at == nil
  end

  @tag scenario: "accounts/FR-087/S2"
  test "the same case updates its entry and marks it unread", ctx do
    case_key = "report:#{ctx.report}"
    first = keep(ctx, %{title: "Report failed", case_key: case_key})

    Ash.Seed.update!(first, %{read_at: DateTime.utc_now()})

    keep(ctx, %{title: "Report failed again", case_key: case_key})
    keep(ctx, %{title: "Report ready", case_key: case_key, subject: :report_ready})
    keep(ctx, %{title: "No case"})

    entries = entries(ctx)
    assert length(entries) == 3
    assert [entry] = Enum.filter(entries, &(&1.subject == :report_failed and &1.case_key))
    assert entry.id == first.id
    assert entry.title == "Report failed again"
    assert entry.read_at == nil
  end

  @tag scenario: "accounts/FR-087/S3"
  test "a release without the in-app channel writes no entry and mails instead", ctx do
    Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
      user_id: ctx.member.id,
      tenant_id: ctx.tenant.id,
      subject: :report_failed,
      subject_ref: ctx.report,
      channel: :in_app,
      enabled: true
    })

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
               }
             )

    assert_email_sent(subject: "Report failed")
    assert entries(ctx) == []
  end

  @day 24 * 60 * 60

  defp ago(days), do: DateTime.add(DateTime.utc_now(), -days * @day, :second)

  defp aged(ctx, read_at, inserted_at) do
    ctx
    |> keep(%{title: "Report failed"})
    |> Ash.Seed.update!(%{read_at: read_at, inserted_at: inserted_at, updated_at: inserted_at})
  end

  defp prune do
    scheduled = AshOban.Info.oban_scheduled_action(InboxEntry, :prune)
    assert scheduled, "InboxEntry declares no AshOban scheduled action named :prune"
    assert :ok = Oban.Testing.perform_job(scheduled.worker, %{}, repo: Lagrange.Platform.TestRepo)
  end

  defp ids(ctx), do: ctx |> entries() |> MapSet.new(& &1.id)

  @tag subject: "Lagrange.Accounts.InboxEntry/prune-read-past-retention-keeps-unread"
  test "the prune removes entries read before the retention age and keeps the rest", ctx do
    _old_read = aged(ctx, ago(181), ago(200))
    young_read = aged(ctx, ago(179), ago(200))
    old_unread = aged(ctx, nil, ago(400))

    prune()

    assert ids(ctx) == MapSet.new([young_read.id, old_unread.id])
  end

  @tag subject: "Lagrange.Accounts.InboxEntry/prune-retention-age-from-config"
  test "the retention age is read from config", ctx do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, [
      {Lagrange.Accounts, notification_inbox_retention_days: 5}
    ])

    _old_read = aged(ctx, ago(6), ago(6))
    young_read = aged(ctx, ago(4), ago(6))

    prune()

    assert ids(ctx) == MapSet.new([young_read.id])
  end
end
