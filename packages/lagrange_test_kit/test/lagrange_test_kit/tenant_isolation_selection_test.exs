defmodule LagrangeTestKit.TenantIsolationSelectionTest do
  @moduledoc "`testing/FR-296`: what the isolation helper selects, and that an empty proof fails."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag scenario: "testing/FR-296/S3"
  @tag subject: "testing/FR-296/S3/attribute-multitenancy-is-proven"
  test "attribute multitenancy without the section is proven, and a lost filter fails" do
    result = TenantIsolation.assert_isolated([KitTest.AttributeTenants])

    for resource <- [KitTest.Order, KitTest.Invoice], action <- [:read, :update, :destroy] do
      assert {resource, action} in result.checked
    end

    assert {KitTest.Order, :by_number} in result.checked

    error = failure(fn -> TenantIsolation.assert_isolated([KitTest.AttributeLeaking]) end)
    assert error.message =~ "KitTest.LeakyOrder :everything (read)"
    refute error.message =~ "KitTest.LeakyOrder :read "
  end

  @tag scenario: "testing/FR-296/S4"
  @tag subject: "testing/FR-296/S4/a-proof-over-nothing-fails"
  test "a proof over nothing fails, naming the domain or each skipped resource" do
    none = failure(fn -> TenantIsolation.assert_isolated([KitTest.NoTenants]) end)
    assert none.message =~ "KitTest.NoTenants"

    skipped = failure(fn -> TenantIsolation.assert_isolated([KitTest.ReadOnlyTenants]) end)
    assert skipped.message =~ "KitTest.Snapshot: no create action to seed a row with"
  end

  @tag scenario: "testing/FR-296/S5"
  @tag subject: "testing/FR-296/S5/named-resources"
  test "named resources are proven and no other" do
    result =
      TenantIsolation.assert_isolated([KitTest.AttributeTenants], resources: [KitTest.Invoice])

    assert Enum.uniq(for {resource, _action} <- result.checked, do: resource) ==
             [KitTest.Invoice]
  end

  @attributed [KitTest.AttributeKept, KitTest.AttributeShared, KitTest.AttributeNumbered]

  @tag scenario: "testing/FR-296/S3"
  @tag subject: "testing/FR-296/S3/policies-without-the-section-are-proven"
  test "attribute multitenancy kept by policies is proven without the section, global and argument reads too" do
    for resource <- @attributed do
      assert Ash.Resource.Info.multitenancy_strategy(resource) == :attribute
      assert Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil) == nil
    end

    assert Ash.Resource.Info.multitenancy_global?(KitTest.AttributeShared)

    assert %{arguments: [%{name: :number, allow_nil?: false}]} =
             Ash.Resource.Info.action(KitTest.AttributeNumbered, :by_number)

    {%{checked: checked}, _skipped} =
      with_io(fn -> TenantIsolation.assert_isolated([KitTest.Attributed]) end)

    for resource <- @attributed,
        action <- [:read, :update, :destroy],
        do: assert({resource, action} in checked)

    error = failure(fn -> TenantIsolation.assert_isolated([KitTest.AttributedLeaking]) end)
    assert error.message =~ "KitTest.AttributeLeaky :everything (read)"
    refute error.message =~ "KitTest.AttributeLeaky :read "
  end

  @tag scenario: "testing/FR-296/S4"
  @tag subject: "testing/FR-296/S4/unseedable-resources-prove-nothing"
  test "a proof whose every resource cannot be seeded fails with each reason" do
    error = failure(fn -> TenantIsolation.assert_isolated([KitTest.Untenanted]) end)
    assert error.message =~ "no action was checked in [KitTest.Untenanted]"

    error =
      failure(fn ->
        TenantIsolation.assert_isolated([KitTest.Isolated],
          resources: [KitTest.Unseedable, KitTest.Ungenerable]
        )
      end)

    assert error.message =~ "no action was checked"
    assert error.message =~ "KitTest.Unseedable"
    assert error.message =~ "could not seed a row through :create"
    assert error.message =~ "KitTest.Ungenerable"
    assert error.message =~ "cannot generate input for :create"
  end

  @tag scenario: "testing/FR-296/S5"
  @tag subject: "testing/FR-296/S5/named-resources-in-place-of-the-domains"
  test "named resources are proven in place of the domains" do
    {%{checked: checked}, _skipped} =
      with_io(fn ->
        TenantIsolation.assert_isolated([KitTest.Attributed], resources: [KitTest.AttributeKept])
      end)

    assert {KitTest.AttributeKept, :read} in checked
    assert Enum.all?(checked, &match?({KitTest.AttributeKept, _}, &1))
  end

  @tag scenario: "testing/FR-296/S6"
  test "a read that hides its own tenant's row fails, unless skip: names its resource" do
    error = failure(fn -> TenantIsolation.assert_isolated([KitTest.GlobalReads]) end)

    assert error.message =~ "do not return their own tenant's row"
    assert error.message =~ "KitTest.StrangersOrder :read"
    refute error.message =~ "KitTest.Attachment"
    assert error.message =~ "`scope:`"
    assert error.message =~ "`skip:`"

    reason = "its read admits only other tenants"

    {%{checked: checked, skipped: skipped}, printed} =
      with_io(fn ->
        TenantIsolation.assert_isolated([KitTest.GlobalReads],
          skip: [{KitTest.StrangersOrder, reason}]
        )
      end)

    refute {KitTest.StrangersOrder, :read} in checked
    assert {KitTest.Attachment, :read} in checked
    assert {KitTest.StrangersOrder, reason} in skipped
    assert printed =~ "skipped KitTest.StrangersOrder: #{reason}"
  end

  @tag subject: "LagrangeTestKit.TenantIsolation/a-read-takes-its-arguments-from-the-seeded-row"
  test "a read takes its arguments from the seeded row, and a read forbidden to the actor is skipped" do
    {%{checked: checked, skipped: skipped}, _printed} =
      with_io(fn ->
        TenantIsolation.assert_isolated([KitTest.GlobalReads], resources: [KitTest.LookedUpOrder])
      end)

    assert {KitTest.LookedUpOrder, :by_ref} in checked
    assert {KitTest.LookedUpOrder, ":sealed is forbidden to the run's actor"} in skipped
  end

  @tag scenario: "testing/FR-296/S6"
  @tag subject: "LagrangeTestKit.TenantIsolation/paired-action-inputs"
  test "a cutoff can reach the seeded row, and both tenants use the same cutoff" do
    own = Ash.UUID.generate()
    other = Ash.UUID.generate()
    cutoff = ~U[2024-03-01 00:00:00.000000Z]

    proof =
      TenantIsolation.assert_isolated([KitTest.Deadlines],
        tenants: {own, other},
        inputs: hold_inputs(cutoff, cutoff)
      )

    assert proof.skipped == []
    assert Enum.sort(proof.checked) == [{KitTest.Hold, :open_until}, {KitTest.Hold, :read}]
    assert_received {:open_until, ^own, ^cutoff}
    assert_received {:open_until, ^other, ^cutoff}
  end

  @tag scenario: "testing/FR-296/S6"
  @tag subject: "LagrangeTestKit.TenantIsolation/cutoff-before-seed"
  test "a seeded deadline beyond the cutoff still fails the proof" do
    cutoff = ~U[2024-02-29 23:59:59.999999Z]
    deadline = ~U[2024-03-01 00:00:00.000000Z]

    error =
      failure(fn ->
        TenantIsolation.assert_isolated([KitTest.Deadlines],
          inputs: hold_inputs(deadline, cutoff)
        )
      end)

    assert error.message =~ "do not return their own tenant's row"
    assert error.message =~ "KitTest.Hold :open_until"
  end

  defp hold_inputs(deadline, cutoff) do
    %{
      {KitTest.Hold, :hold} => %{hold_until: deadline},
      {KitTest.Hold, :open_until} => %{now: cutoff}
    }
  end

  defp failure(fun) do
    {error, _skipped} = with_io(fn -> assert_raise ExUnit.AssertionError, fun end)
    error
  end
end
