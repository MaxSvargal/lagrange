defmodule Lagrange.Accounts.SubjectRefMigrationTest do
  @moduledoc """
  `platform/FR-035`: the migration renaming `notification_preferences.project_ref`
  to `subject_ref` rolls back and forward on seeded rows, keeping every row,
  its unique index and who is notified. Driven through `Ecto.Migrator` inside
  the sandbox.
  """
  # Sync: shared_sandbox -- renames a column of notification_preferences inside the test's transaction.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Notification
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  @version 20_261_017_091_106
  @migration Lagrange.Repo.Migrations.RenameNotificationPreferenceSubjectRef

  unless Code.ensure_loaded?(@migration) do
    Code.require_file(
      "../../../priv/repo/migrations/20261017091106_rename_notification_preference_subject_ref.exs",
      __DIR__
    )
  end

  setup do
    tenant = Generators.Tenancy.active_tenant()
    project_id = Ash.UUID.generate()

    people =
      for _ <- 1..3 do
        {person, _password} = Generators.Accounts.user()
        Generators.Accounts.membership(person, tenant)
        person
      end

    [first, second, third] = people

    for {person, subject, ref, enabled} <- [
          {first, :report_failed, project_id, true},
          {second, :report_failed, project_id, false},
          {second, :report_ready, project_id, true},
          {first, :member_joined, nil, true},
          {third, :member_joined, nil, true}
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

    %{tenant: tenant, project_id: project_id}
  end

  @tag subject: "Lagrange.Accounts/rows-survive-a-subject-ref-rollback"
  test "rows, their unique index and recipients survive a rollback and a forward run", ctx do
    before = {rows("subject_ref", ctx.tenant.id), recipients(ctx)}
    assert [report_failed: [_], report_ready: [_], member_joined: [_, _]] = elem(before, 1)

    migrate(:down)

    assert columns() == ["project_ref"]
    assert index_columns() =~ "project_ref"
    assert rows("project_ref", ctx.tenant.id) == elem(before, 0)

    migrate(:up)

    assert columns() == ["subject_ref"]
    assert index_columns() =~ "subject_ref"
    assert index_columns() =~ "NULLS NOT DISTINCT"
    assert {rows("subject_ref", ctx.tenant.id), recipients(ctx)} == before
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

  defp rows(column, tenant_id) do
    %{rows: rows} =
      Repo.query!(
        "SELECT user_id, subject, #{column}, enabled FROM notification_preferences " <>
          "WHERE tenant_id = $1 ORDER BY user_id, subject",
        [Ecto.UUID.dump!(tenant_id)]
      )

    rows
  end

  defp columns do
    %{rows: rows} =
      Repo.query!("""
      SELECT column_name FROM information_schema.columns
      WHERE table_name = 'notification_preferences'
        AND column_name IN ('project_ref', 'subject_ref')
      """)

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

  defp migrate(direction) do
    assert [@version] ==
             Ecto.Migrator.run(Repo, [{@version, @migration}], direction,
               all: true,
               log: false,
               migration_lock: false
             )
  end
end
