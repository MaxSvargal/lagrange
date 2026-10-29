defmodule Lagrange.Accounts.DeclaredPreferencesTest do
  @moduledoc """
  `platform/FR-035/S3` -- a write of an undeclared subject or kind is refused,
  naming the field; a stored row the product no longer declares still reads,
  and the notification path skips it and logs its subject once.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  import ExUnit.CaptureLog

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Notification
  alias Lagrange.Product.Declaration
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {holder, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(holder, tenant)
    %{tenant: tenant, holder: holder}
  end

  defp subset(values), do: map(nonempty(list_of(member_of(values))), &Enum.uniq/1)

  defp orphans(prefix) do
    map(
      positive_integer(),
      &String.to_atom("#{prefix}_#{&1}_#{System.unique_integer([:positive])}")
    )
  end

  defp store!(table, fields) do
    {1, _} =
      Lagrange.Platform.TestRepo.insert_all(table, [Map.put(fields, :id, Ecto.UUID.bingenerate())])
  end

  defp refused_field({:error, %Ash.Error.Invalid{errors: errors}}),
    do: Enum.map(errors, & &1.field)

  defp refused_field(other), do: other

  @tag scenario: "platform/FR-035/S3"
  property "notification subjects: undeclared writes are refused, orphaned rows still read",
           ctx do
    check all(
            declared <- subset(Declaration.subject_names()),
            orphaned <- list_of(orphans("orphaned_subject"), min_length: 1, max_length: 3)
          ) do
      tenant_id = Ash.UUID.generate()

      for subject <- declared do
        assert {:ok, %{subject: ^subject}} =
                 Accounts.set_notification_preference(
                   %{
                     user_id: ctx.holder.id,
                     tenant_id: tenant_id,
                     subject: subject,
                     enabled: true
                   },
                   actor: ctx.holder
                 )
      end

      for subject <- orphaned do
        assert [:subject] ==
                 refused_field(
                   Accounts.set_notification_preference(
                     %{
                       user_id: ctx.holder.id,
                       tenant_id: tenant_id,
                       subject: subject,
                       enabled: true
                     },
                     actor: ctx.holder
                   )
                 )

        store!("notification_preferences", %{
          tenant_id: Ecto.UUID.dump!(tenant_id),
          user_id: Ecto.UUID.dump!(ctx.holder.id),
          subject: Atom.to_string(subject),
          enabled: true
        })
      end

      assert {:ok, rows} = Accounts.notification_preferences_in(tenant_id, actor: ctx.holder)
      assert Enum.sort(Enum.map(rows, & &1.subject)) == Enum.sort(declared ++ orphaned)
    end
  end

  @tag subject: "Lagrange.Accounts/guidance-kinds-undeclared-writes-refused"
  property "guidance kinds: undeclared writes are refused, orphaned rows still read" do
    check all(
            declared <- subset(Declaration.kinds()),
            orphaned <- list_of(orphans("orphaned_kind"), min_length: 1, max_length: 3)
          ) do
      {person, _password} = Generators.Accounts.user()

      for kind <- declared do
        assert {:ok, %{kind: ^kind}} =
                 Accounts.set_guidance(%{user_id: person.id, kind: kind, muted: true},
                   actor: person
                 )
      end

      for kind <- orphaned do
        assert [:kind] ==
                 refused_field(
                   Accounts.set_guidance(%{user_id: person.id, kind: kind, muted: true},
                     actor: person
                   )
                 )

        store!("guidance_preferences", %{
          user_id: Ecto.UUID.dump!(person.id),
          kind: Atom.to_string(kind),
          muted: true
        })
      end

      assert Enum.sort(Enum.map(Accounts.guidance_preferences!(actor: person), & &1.kind)) ==
               Enum.sort(declared ++ orphaned)

      assert Accounts.muted_guidance(person) == MapSet.new(declared ++ orphaned)
    end
  end

  @tag subject: "Lagrange.Accounts/notification-path-skips-orphaned-subject"
  test "the notification path skips an orphaned subject and logs it once", ctx do
    subject = String.to_atom("orphaned_subject_#{System.unique_integer([:positive])}")

    store!("notification_preferences", %{
      tenant_id: Ecto.UUID.dump!(ctx.tenant.id),
      user_id: Ecto.UUID.dump!(ctx.holder.id),
      subject: Atom.to_string(subject),
      enabled: true
    })

    first =
      capture_log(fn -> assert Notification.recipients(ctx.tenant.id, subject, nil) == [] end)

    second =
      capture_log(fn -> assert Notification.recipients(ctx.tenant.id, subject, nil) == [] end)

    assert first =~ inspect(subject)
    refute second =~ inspect(subject)
  end
end
