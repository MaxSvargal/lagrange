defmodule Lagrange.Accounts.PreferenceChannelMigrationTest do
  @moduledoc """
  `accounts/FR-041`: the migration adding `notification_preferences.channel`
  rolls back and forward on seeded rows. Forward backfills every row with
  `email` and widens the unique index; back drops the messenger rows, which
  the older schema cannot hold, and keeps every email row and who is
  notified. Driven through `Ecto.Migrator` inside the sandbox.
  """
  # Sync: shared_sandbox -- adds and drops a column of notification_preferences inside the test's transaction.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.NotificationPreference
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  @version 20_261_022_090_343
  @migration Lagrange.Repo.Migrations.NotifyThroughTelegram

  @migrations Path.expand("../../../priv/repo/migrations", __DIR__)

  setup do
    tenant = Generators.Tenancy.active_tenant()
    project_id = Ash.UUID.generate()

    [first, second] =
      for _ <- 1..2 do
        {person, _password} = Generators.Accounts.user()
        Generators.Accounts.membership(person, tenant)
        person
      end

    for {person, subject, ref, enabled} <- [
          {first, :report_failed, project_id, true},
          {second, :report_failed, project_id, false},
          {second, :report_ready, project_id, true},
          {first, :member_joined, nil, true}
        ] do
      {:ok, _row} =
        Accounts.set_notification_preference(
          %{
            user_id: person.id,
            tenant_id: tenant.id,
            subject: subject,
            subject_ref: ref,
            enabled: enabled
          },
          actor: person
        )
    end

    Ash.Seed.seed!(NotificationPreference, %{
      user_id: first.id,
      tenant_id: tenant.id,
      subject: :report_failed,
      subject_ref: project_id,
      channel: :telegram,
      enabled: true
    })

    %{tenant: tenant, project_id: project_id}
  end

  @tag subject: "Lagrange.Accounts/email-rows-survive-a-channel-rollback"
  test "email rows, their unique index and recipients survive a rollback and a forward run",
       ctx do
    before = recipients(ctx)
    email_rows = rows(ctx.tenant.id, "WHERE channel = 'email' AND")
    assert length(email_rows) == 4
    assert length(rows(ctx.tenant.id, "WHERE")) == 5

    migrate(:down)

    refute "channel" in columns()
    refute "messenger_links" in tables()
    refute index_columns() =~ "channel"
    assert rows(ctx.tenant.id, "WHERE") == email_rows

    migrate(:up)

    assert "channel" in columns()
    assert "messenger_links" in tables()
    assert index_columns() =~ "channel"
    assert index_columns() =~ "NULLS NOT DISTINCT"
    assert rows(ctx.tenant.id, "WHERE channel = 'email' AND") == email_rows
    assert rows(ctx.tenant.id, "WHERE") == email_rows
    assert recipients(ctx) == before
  end

  defp recipients(ctx) do
    for {subject, ref} <- [
          report_failed: ctx.project_id,
          report_ready: ctx.project_id,
          member_joined: nil
        ],
        do: {subject, ctx.tenant.id |> Notification.recipients(subject, ref) |> ids()}
  end

  defp ids(users), do: users |> Enum.map(& &1.id) |> Enum.sort()

  defp rows(tenant_id, where) do
    %{rows: rows} =
      Repo.query!(
        "SELECT user_id, subject, subject_ref, enabled FROM notification_preferences " <>
          "#{where} tenant_id = $1 ORDER BY user_id, subject",
        [Ecto.UUID.dump!(tenant_id)]
      )

    rows
  end

  defp columns do
    %{rows: rows} =
      Repo.query!("""
      SELECT column_name FROM information_schema.columns
      WHERE table_name = 'notification_preferences'
      """)

    List.flatten(rows)
  end

  defp tables do
    %{rows: rows} =
      Repo.query!(
        "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'"
      )

    List.flatten(rows)
  end

  defp index_columns do
    %{rows: [[definition]]} =
      Repo.query!("""
      SELECT indexdef FROM pg_indexes
      WHERE indexname = 'notification_preferences_unique_preference_index'
      """)

    definition
  end

  defp source do
    unless Code.ensure_loaded?(@migration),
      do: Code.compile_file(Path.join(@migrations, "#{@version}_notify_through_telegram.exs"))

    [{@version, @migration}]
  end

  defp migrate(direction) do
    assert [@version] ==
             Ecto.Migrator.run(Repo, source(), direction,
               to: @version,
               log: false,
               migration_lock: false
             )
  end
end
