defmodule Lagrange.Accounts.NotificationPreferenceTest do
  @moduledoc """
    `accounts/FR-011` — a person decides for themselves what they are told about.

    ## Why the uniqueness scenario is a property and not a pair of writes

    `accounts/FR-011/S4` is the scenario the obvious declaration fails, and it
    fails it for exactly one member of the subject set: `:member_joined` names no
    project, so its `subject_ref` is null, and PostgreSQL's default
    `NULLS DISTINCT` lets every null row be its own row. A hand-written pair
    would pass against `identity/3` with or without `nils_distinct?: false` as
    long as the pair chosen happened to name a project. So the oracle here is the
    row count under generated repetition over the whole subject set crossed with
    "names a project" and "does not", which cannot be satisfied by the
    declaration that only half-works.

    ## Why a fresh `tenant_id` per property run rather than a fresh organization

    `tenant_id` carries no foreign key — that is D1's placement argument, and it
    is what lets each run of the property work in a namespace of its own without
    provisioning an organization for it. The row count assertion is therefore
    exact rather than a delta: every row the read returns was written by the run
    asserting on it.
      Promoted out of `openspec/changes/notify-a-run-failure-and-a-new-member`,
    which graded it as a contract scenario. A scenario test stops running the day
    its change is archived, and nothing else in the daily suite covered this, so
    it lives here now and runs on every `mix test`.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  alias Lagrange.Accounts.Notification
  alias Lagrange.Platform.TestSupport.Generators

  @subjects [:report_failed, :report_ready, :member_joined]

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {holder, _password} = Generators.Accounts.user()
    {onlooker, _password} = Generators.Accounts.user()

    # Both are members of the same organization, which is the point of
    # The refusal must not come from the onlooker being
    # a stranger to the organization.
    Generators.Accounts.membership(holder, tenant)
    Generators.Accounts.membership(onlooker, tenant)

    %{tenant: tenant, holder: holder, onlooker: onlooker}
  end

  describe "nothing asked for, nothing sent" do
    @describetag scenario: "accounts/FR-011/S1"

    # Graded at `Lagrange.Accounts.Notification.recipients/4`, not at
    # `Swoosh.Adapters.Test`: the rule holds for every subject, and the three
    # subjects reach mail through three events (a terminal transition, a sandbox
    # stop, an accepted invitation). At the mail path this would grade three
    # paths rather than one rule.
    #
    # `recipients/4` is the one place the rule lives: every sender and
    # every worker asks it, so an empty answer here IS "mailed nothing", and
    # the per-subject mail assertions are `accounts/FR-012/S1`,
    # `agents/FR-003/S1` and `sandbox/FR-106/S1`.
    @tag subject: "Lagrange.Accounts/person-holding-row-subject-recipient"
    test "a person holding no row for a subject is no recipient of it", %{
      tenant: tenant,
      holder: holder
    } do
      for subject <- @subjects do
        assert Notification.recipients(tenant.id, subject, nil) == [],
               "#{inspect(subject)} found a recipient with no preference row written. " <>
                 "Absence is silence (accounts/FR-011), not a default."

        assert Notification.recipients(tenant.id, subject, Ash.UUID.generate()) == []
      end

      # The holder exists, is a member, and is found once they ask — so the
      # emptiness above is the missing row rather than a read that finds nobody
      # ever.
      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :member_joined,
            enabled: true
          },
          actor: holder
        )

      assert [%{id: found}] = Notification.recipients(tenant.id, :member_joined, nil)
      assert found == holder.id
    end

    @tag subject: "Lagrange.Accounts/person-holding-disabled-row-recipient"
    test "a person holding a disabled row is no recipient either", %{
      tenant: tenant,
      holder: holder
    } do
      for subject <- @subjects do
        {:ok, _preference} =
          Lagrange.Accounts.set_notification_preference(
            %{
              user_id: holder.id,
              tenant_id: tenant.id,
              subject: subject,
              enabled: false
            },
            actor: holder
          )

        assert Notification.recipients(tenant.id, subject, nil) == [],
               "#{inspect(subject)} found a recipient whose switch is off. A row that " <>
                 "is off and a row that is absent are the same answer."
      end
    end

    @tag subject: "Lagrange.Accounts/member-another-organization-recipient"
    test "a member of another organization is no recipient", %{holder: holder} do
      other = Generators.Tenancy.active_tenant()
      Generators.Accounts.membership(holder, other)

      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: other.id,
            subject: :member_joined,
            enabled: true
          },
          actor: holder
        )

      assert [%{id: found}] = Notification.recipients(other.id, :member_joined, nil)
      assert found == holder.id
    end

    @tag subject: "Lagrange.Accounts/person-withdrawn-organization-recipient"
    test "a person withdrawn from the organization is no recipient", %{
      tenant: tenant,
      holder: holder
    } do
      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :member_joined,
            enabled: true
          },
          actor: holder
        )

      assert [_recipient] = Notification.recipients(tenant.id, :member_joined, nil)

      {:ok, membership} =
        Lagrange.Accounts.membership_for(holder.id, tenant.id, authorize?: false)

      :ok = Lagrange.Accounts.withdraw_membership(membership, authorize?: false)

      # Nothing withdraws the preference row itself (D7's accepted cost), so
      # the intersection with current grants is what stops the mail.
      assert Notification.recipients(tenant.id, :member_joined, nil) == []
    end

    @tag subject: "Lagrange.Accounts/person-named-except-recipient"
    test "the person named in :except is no recipient", %{tenant: tenant, holder: holder} do
      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :member_joined,
            enabled: true
          },
          actor: holder
        )

      assert Notification.recipients(tenant.id, :member_joined, nil, except: [holder.id]) == []
    end
  end

  describe "a preference is the holder's own" do
    @describetag scenario: "accounts/FR-011/S2"

    @tag subject: "Lagrange.Accounts/holder-reads-their-rows"
    test "the holder reads their own rows", %{tenant: tenant, holder: holder} do
      project_ref = Ash.UUID.generate()

      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :report_failed,
            subject_ref: project_ref,
            enabled: true
          },
          actor: holder
        )

      assert {:ok, [preference]} =
               Lagrange.Accounts.notification_preferences_in(tenant.id, actor: holder)

      assert preference.user_id == holder.id
      assert preference.subject == :report_failed
      assert preference.enabled
    end

    @tag subject: "Lagrange.Accounts/second-member-same-organization-reads"
    test "a second member of the same organization reads none of them", %{
      tenant: tenant,
      holder: holder,
      onlooker: onlooker
    } do
      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :member_joined,
            enabled: true
          },
          actor: holder
        )

      assert {:ok, []} =
               Lagrange.Accounts.notification_preferences_in(tenant.id, actor: onlooker)
    end

    @tag subject: "Lagrange.Accounts/second-member-same-organization-write"
    test "a second member of the same organization cannot write them", %{
      tenant: tenant,
      holder: holder,
      onlooker: onlooker
    } do
      assert {:error, %Ash.Error.Forbidden{}} =
               Lagrange.Accounts.set_notification_preference(
                 %{
                   user_id: holder.id,
                   tenant_id: tenant.id,
                   subject: :member_joined,
                   enabled: true
                 },
                 actor: onlooker
               )

      # And nothing was written under the onlooker's own name either, which is
      # the failure mode a create policy written as a filter expression would
      # have: silently relating the row to whoever asked.
      assert {:ok, []} =
               Lagrange.Accounts.notification_preferences_in(tenant.id, actor: onlooker)

      assert {:ok, []} = Lagrange.Accounts.notification_preferences_in(tenant.id, actor: holder)
    end

    @tag subject: "Lagrange.Accounts/unauthenticated-read-refused-rather-answered"
    test "an unauthenticated read is refused rather than answered with every row", %{
      tenant: tenant,
      holder: holder
    } do
      {:ok, _preference} =
        Lagrange.Accounts.set_notification_preference(
          %{
            user_id: holder.id,
            tenant_id: tenant.id,
            subject: :report_ready,
            subject_ref: Ash.UUID.generate(),
            enabled: true
          },
          actor: holder
        )

      # MEASURED: Ash refuses rather than filtering, because `^actor(:id)`
      # cannot be resolved with no actor at all. Either answer satisfies
      # `FR-033`'s "fail toward refusing"; this asserts the one the platform
      # actually gives, so the assertion notices if it becomes a filter that
      # returns everything.
      assert {:error, %Ash.Error.Forbidden{}} =
               Lagrange.Accounts.notification_preferences_in(tenant.id, actor: nil)
    end
  end

  describe "a subject the platform cannot notify about" do
    @describetag scenario: "accounts/FR-011/S3"

    @tag subject: "Lagrange.Accounts/refused-naming-subject"
    test "it is refused, naming the subject", %{tenant: tenant, holder: holder} do
      assert {:error, %Ash.Error.Invalid{} = error} =
               Lagrange.Accounts.set_notification_preference(
                 %{
                   user_id: holder.id,
                   tenant_id: tenant.id,
                   subject: :invoice_issued,
                   enabled: true
                 },
                 actor: holder
               )

      assert :subject in Enum.map(error.errors, & &1.field)

      # Refused, not accepted-and-ignored: the second half of the scenario.
      assert {:ok, []} = Lagrange.Accounts.notification_preferences_in(tenant.id, actor: holder)
    end

    @tag subject: "Lagrange.Accounts/whole-closed-set-accepted-refusal"
    test "the whole closed set is accepted, so the refusal above is about the set", %{
      tenant: tenant,
      holder: holder
    } do
      for subject <- @subjects do
        assert {:ok, _preference} =
                 Lagrange.Accounts.set_notification_preference(
                   %{
                     user_id: holder.id,
                     tenant_id: tenant.id,
                     subject: subject,
                     enabled: true
                   },
                   actor: holder
                 )
      end
    end
  end

  describe "setting the same preference twice" do
    @describetag scenario: "accounts/FR-011/S4"

    property "repetition leaves one row for every subject, project or none", %{holder: holder} do
      check all(
              subject <- StreamData.member_of(@subjects),
              names_a_project <- StreamData.boolean(),
              repetitions <- StreamData.integer(2..5),
              enabled_values <- StreamData.list_of(StreamData.boolean(), length: repetitions),
              max_runs: 30
            ) do
        # Fresh per run, and neither column carries a foreign key, so
        # the read below returns exactly the rows this run wrote.
        tenant_id = Ash.UUID.generate()
        project_ref = if names_a_project, do: Ash.UUID.generate(), else: nil

        for enabled <- enabled_values do
          assert {:ok, _preference} =
                   Lagrange.Accounts.set_notification_preference(
                     %{
                       user_id: holder.id,
                       tenant_id: tenant_id,
                       subject: subject,
                       subject_ref: project_ref,
                       enabled: enabled
                     },
                     actor: holder
                   )
        end

        assert {:ok, rows} =
                 Lagrange.Accounts.notification_preferences_in(tenant_id, actor: holder)

        assert length(rows) == 1,
               "#{inspect(subject)} with project_ref #{inspect(project_ref)} left " <>
                 "#{length(rows)} rows after #{repetitions} sets. A null subject_ref " <>
                 "duplicating is the identity's nils_distinct?: false going missing."

        [row] = rows
        assert row.subject == subject
        assert row.subject_ref == project_ref

        # The upsert updates rather than ignoring: the row holds the last
        # answer, not the first.
        assert row.enabled == List.last(enabled_values)
      end
    end
  end
end
