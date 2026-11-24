defmodule Lagrange.Resource.InvariantsTest do
  @moduledoc "`platform/FR-127`: a declared invariant is checked in the transaction that could break it."
  use Lagrange.Resource.Test.DataCase, async: true

  alias Lagrange.Resource.Test.Compile
  alias Lagrange.Resource.Test.InvariantFixtures.{Domain, Grant}

  for {label, declaration, message} <- [
        {"a field `on` does not have",
         "holds: expr(credit_left >= 0), after: [:draw], enforce: :refuse",
         ~r/invariant :broken reads :credit_left/},
        {"a field across a relationship that does not exist",
         "holds: expr(owner.credits_left >= 0), after: [:draw], enforce: :refuse",
         ~r/invariant :broken reads :owner/},
        {"an action the resource does not have",
         "holds: expr(credits_left >= 0), after: [:withdraw], enforce: :refuse",
         ~r/invariant :broken names :withdraw in `after`/},
        {"an action that writes nothing",
         "holds: expr(credits_left >= 0), after: [:read], enforce: :refuse",
         ~r/invariant :broken names :read in `after`/},
        {"another resource's rows without keys",
         "on: Lagrange.Resource.Test.InvariantFixtures.Other, holds: expr(true), after: [:draw], enforce: :refuse",
         ~r/invariant :broken is on .* names no `keys`/}
      ] do
    @tag scenario: "platform/FR-127/S3"
    @tag subject: "platform/FR-127/S3/#{label}-does-not-compile"
    test "#{label} does not compile" do
      module = Compile.unique(__MODULE__)

      source = """
      defmodule #{inspect(module)} do
        use Ash.Resource,
          domain: #{inspect(Domain)},
          data_layer: Ash.DataLayer.Ets,
          extensions: [Lagrange.Resource.Invariants]

        attributes do
          uuid_primary_key(:id)
          attribute(:credits_left, :integer, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read, create: :*])

          update :draw do
            accept([:credits_left])
          end
        end

        invariants do
          invariant(:broken, #{unquote(declaration)}, explain: "No credits left.")
        end
      end
      """

      assert {:error, %Spark.Error.DslError{} = error} = Compile.compile(source, module)
      assert Exception.message(error) =~ unquote(Macro.escape(message))
    end
  end

  defp never_overdrawn(holds, after_actions) do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: #{inspect(Domain)},
        data_layer: Ash.DataLayer.Ets,
        extensions: [Lagrange.Resource.Invariants]

      attributes do
        uuid_primary_key(:id)
        attribute(:credits_left, :integer, allow_nil?: false, default: 0, public?: true)
      end

      actions do
        defaults([:read, create: [:credits_left]])

        update :draw do
          accept([:credits_left])
        end
      end

      invariants do
        invariant(:never_overdrawn,
          holds: expr(#{holds}),
          after: #{inspect(after_actions)},
          enforce: :refuse,
          explain: "A grant cannot be drawn below zero."
        )
      end
    end
    """

    Compile.compile(source, module)
  end

  @tag subject: "platform/FR-127/known-fields-and-actions-compile"
  test "a declaration naming known fields and actions compiles" do
    assert {:ok, _module} = never_overdrawn("credits_left >= 0", [:draw])
  end

  @tag scenario: "platform/FR-127/S3"
  @tag subject: "platform/FR-127/S3/an-unknown-field-does-not-compile"
  test "an unknown field does not compile" do
    assert {:error, %Spark.Error.DslError{} = error} =
             never_overdrawn("credit_left >= 0", [:draw])

    assert Exception.message(error) =~ ":never_overdrawn reads :credit_left, which"
  end

  @tag subject: "platform/FR-127/an-unknown-action-does-not-compile"
  test "an unknown action in after does not compile" do
    assert {:error, %Spark.Error.DslError{} = error} =
             never_overdrawn("credits_left >= 0", [:withdraw])

    assert Exception.message(error) =~ ":never_overdrawn names :withdraw in `after`"
  end

  for action <- [:draw, :draw_in_memory] do
    @tag scenario: "platform/FR-127/S1"
    @tag subject: "platform/FR-127/S1/#{action}-that-overdraws-is-refused-with"
    test "#{action} that overdraws is refused with the explained text and leaves no row written" do
      grant = grant(5)

      assert {:error, %Ash.Error.Invalid{errors: [error]}} = draw(grant, 10, unquote(action))
      assert %Ash.Error.Changes.InvalidChanges{fields: nil} = error
      assert error.message == "This grant has no credits left."
      assert left(grant) == 5
    end

    @tag scenario: "platform/FR-127/S2"
    @tag subject: "platform/FR-127/S2/#{action}-beside-a-row-already-broken-succeeds"
    test "#{action} beside a row already broken succeeds" do
      broken = grant(-5)
      grant = grant(15)

      assert {:ok, %{credits_left: 10}} = draw(grant, 5, unquote(action))
      assert left(broken) == -5
    end
  end

  @tag scenario: "platform/FR-127/S1"
  @tag subject: "platform/FR-127/S1/an-atomic-bulk-draw-that-overdraws-one"
  test "an atomic bulk draw that overdraws one grant writes none" do
    grants = [grant(20), grant(5)]

    assert %Ash.BulkResult{status: :error, errors: [error]} =
             Grant
             |> Ash.Query.for_read(:read, %{}, tenant: "a")
             |> Ash.bulk_update(:draw, %{credits: 10}, tenant: "a", return_errors?: true)

    assert Exception.message(error) =~ "This grant has no credits left."
    assert Enum.map(grants, &left/1) == [20, 5]
  end

  @tag scenario: "platform/FR-127/S1"
  @tag subject: "platform/FR-127/S1/the-rows-keys-names-are-the-rows-checked"
  test "the rows `keys` names are the rows checked" do
    payer = grant(5)
    paid = grant(-5)

    assert {:error, %Ash.Error.Invalid{} = error} = pay(paid, payer, 10)
    assert Exception.message(error) =~ "The payer has no credits left."
    assert {left(paid), left(payer)} == {-5, 5}

    assert {:ok, %{credits_left: -1}} = pay(paid, payer, 4)
    assert left(payer) == 1
  end

  defp grant(credits, tenant \\ "a"),
    do: Ash.Seed.seed!(Grant, %{tenant_id: tenant, credits_left: credits}, tenant: tenant)

  defp draw(grant, credits, action),
    do: Ash.update(grant, %{credits: credits}, action: action, tenant: grant.tenant_id)

  defp pay(grant, payer, credits) do
    Ash.update(grant, %{credits: credits, payer_id: payer.id},
      action: :pay_from,
      tenant: grant.tenant_id
    )
  end

  defp left(grant), do: Ash.reload!(grant, tenant: grant.tenant_id).credits_left
end
