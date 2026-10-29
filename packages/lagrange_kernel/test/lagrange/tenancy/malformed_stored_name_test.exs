defmodule Lagrange.Tenancy.MalformedStoredNameTest do
  @moduledoc """
  A tenant whose stored name violates the character rule can still be driven
  through its lifecycle (017 `FR-054`, against 002 `FR-005a`).

  ⚠️ `Lagrange.Tenancy.Validations.NameIsWellFormed` reads the name with
  `Ash.Changeset.get_attribute/2`, which falls back to `changeset.data` when
  the field is not being changed.

  `activate`, `suspend`, `resume` and `offboard` change no name, so a name
  check run on them would test the **stored** name and leave such a tenant
  un-suspendable and un-offboardable, by an operator or by anybody.

  The attribute constraints (`min_length: 1` and a max length) cannot reject
  whitespace, a `U+2028`, a newline or a zero-width space, and rows written
  before the character rule are unvalidated. The rows below are written with a
  direct `INSERT` because the domain would refuse such a name while rows on
  disk still hold one.

  A validation whose purpose is to stop a bad name being **written** must not
  become a lock on a row that already holds one.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: 7ada726ab, a malformed stored name blocked suspending or offboarding a tenant

  require Ash.Query

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Platform.TestSupport.Generators

  # Each of these is refused by `Lagrange.Tenancy.TenantName.validate/1` and
  # accepted by the attribute's own constraints, which is what makes it a shape
  # that can be stored and then not moved.
  #
  #   "   "            trims to "", so `:name_required` -- three characters long
  #   "acme\u2028ltd"  `Zl`, in neither `Cc` nor `Cf`, not at an edge
  #   "acme\nltd"      `Cc`
  #   "acme\u200Bltd"  `Cf`
  @malformed [
    {"is whitespace only", "   "},
    {"holds a Unicode line separator", "acme\u2028ltd"},
    {"holds a newline", "acme\nltd"},
    {"holds a zero-width space", "acme\u200Bltd"}
  ]

  for {label, malformed_name} <- @malformed do
    @tag subject:
           "Lagrange.Tenancy/active-tenant-stored-name-still/#{label} can still be suspended"
    test "an active tenant whose stored name #{label} can still be suspended" do
      admin = Generators.Accounts.platform_admin()
      tenant = tenant_stored_with_name(unquote(malformed_name), :active)

      # ⚠️ `match?/2` rather than `assert {:ok, _} = …`: a failing match raises
      # `MatchError` and discards the message that explains the failure.
      outcome = Tenancy.suspend_tenant(tenant, "non-payment", actor: admin)

      assert match?({:ok, _suspended}, outcome),
             """
             A tenant could not be suspended because of the name already stored
             on it.

             Suspension is how this platform stops serving a tenant. A row that
             cannot be suspended is one an operator cannot stop -- for
             non-payment, for abuse, for a security incident -- and the reason
             given is a character in a name nobody is trying to change.

             stored name: #{inspect(unquote(malformed_name))}
             refused with: #{inspect(outcome)}
             """

      assert elem(outcome, 1).state == :suspended
    end

    @tag subject:
           "Lagrange.Tenancy/active-tenant-stored-name-still-offboarded/#{label} can still be offboarded"
    test "an active tenant whose stored name #{label} can still be offboarded" do
      admin = Generators.Accounts.platform_admin()
      tenant = tenant_stored_with_name(unquote(malformed_name), :active)

      outcome = Tenancy.offboard_tenant(tenant, actor: admin)

      assert match?({:ok, _offboarding}, outcome),
             """
             A tenant could not begin offboarding because of the name already
             stored on it.

             This is the worse half. Offboarding is the only route out of the
             platform, so this row cannot be suspended, cannot be torn down, and
             cannot be deleted -- a deletion request has no path to completion
             for as long as the name sits in the column.

             stored name: #{inspect(unquote(malformed_name))}
             refused with: #{inspect(outcome)}
             """

      assert elem(outcome, 1).state == :offboarding
    end
  end

  @tag subject: "Lagrange.Tenancy/suspended-tenant-malformed-stored-name"
  test "a suspended tenant with a malformed stored name can still be resumed" do
    admin = Generators.Accounts.platform_admin()
    tenant = tenant_stored_with_name("acme\u2028ltd", :suspended)

    outcome = Tenancy.resume_tenant(tenant, actor: admin)

    assert match?({:ok, _resumed}, outcome),
           """
           A suspended tenant could not be returned to service because of the
           name already stored on it.

           The mirror of the suspension case, and it is why "just suspend it"
           is not a workaround: the row is stuck wherever it happens to be.

           refused with: #{inspect(outcome)}
           """

    assert elem(outcome, 1).state == :active
  end

  # ---------------------------------------------------------------------------

  # A row on disk, written without the character rule.
  #
  # ⚠️ The direct `INSERT` is the subject, not a shortcut: `Tenant.state` is
  # `writable? false` and every domain path validates the name, so the state
  # under test can be neither constructed nor repaired through the domain.
  defp tenant_stored_with_name(name, state) do
    # ⚠️ v7, not v4: `Tenant`'s `uuid_v7_primary_key` type refuses to *load* a
    # v4, so the row would read back as an `ArgumentError`.
    id = Ash.UUIDv7.generate()

    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        """
        INSERT INTO tenants (id, name, state, state_changed_at, inserted_at, updated_at)
        VALUES ($1, $2, $3, now() AT TIME ZONE 'utc', now() AT TIME ZONE 'utc', now() AT TIME ZONE 'utc')
        """,
        [Ecto.UUID.dump!(id), name, to_string(state)]
      )

    stored = Ash.read_one!(Ash.Query.filter(Tenant, id == ^id), authorize?: false)

    assert stored.name == name, "the row under test does not hold the name this test is about"
    assert stored.state == state, "the row under test is not in the state this test is about"

    stored
  end
end
