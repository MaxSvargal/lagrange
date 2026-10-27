# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/derived_test.exs.
# A scenario test stops running the day its change is archived.

unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.DerivedTest do
  @moduledoc """
  `verification/FR-013` to `verification/FR-015`: access and transition
  refusals derived from declarations, and examples as table rows.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp compile!(subject, examples) do
    assert {:ok, companion} = compile(subject, examples)
    companion
  end

  defp compile(subject, examples) do
    name = Fixtures.unique("DerivedExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: #{subject}, register: false

    #{examples}
    end
    """

    with {:ok, _} <- Fixtures.compile(source), do: {:ok, Module.concat([name])}
  end

  defp run!(companion, key) do
    test = Fixtures.test_for(companion, key)
    assert test, "the companion holds a test tagged subject: #{key}"
    Fixtures.run_test(companion, test)
  end

  defp note(bypass) do
    assert {:ok, _} = Fixtures.ensure(:note)
    name = Fixtures.unique("Note")

    assert {:ok, _} =
             Fixtures.compile("""
             defmodule #{name} do
               use Ash.Resource,
                 domain: __FX__.Domain,
                 data_layer: Ash.DataLayer.Ets,
                 authorizers: [Ash.Policy.Authorizer],
                 extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

               ets do
                 private?(true)
               end

               tenant_isolation do
                 isolated?(true)
               end

               attributes do
                 uuid_primary_key(:id)
                 attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
                 attribute(:body, :string, allow_nil?: false, public?: true)
               end

               actions do
                 defaults([:read, create: [:tenant_id, :body]])

                 update :edit do
                   accept([:body])
                 end
               end

               policies do
                 #{bypass}

                 policy always() do
                   authorize_if(expr(tenant_id == ^context(:tenant_id)))
                 end
               end

               verification do
                 outcomes(:edit, [:ok, :forbidden])
               end
             end
             """)

    name
  end

  defp ticket(guard) do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    name = Fixtures.unique("Ticket")

    assert {:ok, _} =
             Fixtures.compile("""
             defmodule #{name} do
               use Ash.Resource,
                 domain: __FX__.Domain,
                 data_layer: Ash.DataLayer.Ets,
                 extensions: [Lagrange.Resource.Verification]

               ets do
                 private?(true)
               end

               attributes do
                 uuid_primary_key(:id)

                 attribute(:status, :atom,
                   allow_nil?: false,
                   default: :open,
                   public?: true,
                   constraints: [one_of: [:open, :closed, :archived]]
                 )
               end

               actions do
                 defaults([:read, create: [:status]])

                 update :close do
                   require_atomic?(false)
                   #{guard}
                   change(set_attribute(:status, :closed))
                 end
               end

               verification do
                 outcomes(:close, [:ok, {:invalid, :status}])
                 transition(:close, from: [:open])
               end
             end
             """)

    name
  end

  @close """
    example :closes do
      given ticket: {__TICKET__, status: :open}
      on :ticket
      expect %{status: :closed}
    end
  """

  @tag scenario: "verification/FR-013/S1"
  test "a member's ok example of an isolated update derives an other-tenant refusal" do
    note = note("")

    companion =
      compile!("{#{note}, :edit}", """
        example :edits do
          given note: {#{note}, body: "draft"}
          on :note
          input body: "final"
          expect %{body: "final"}
        end
      """)

    key = "#{note}.edit/another_tenant"

    assert %{outcome: :forbidden, actor: :other_tenant} =
             Lagrange.Examples.Info.example(companion, :another_tenant)

    run!(companion, key)
  end

  @tag scenario: "verification/FR-013/S2"
  test "a policy that lets every actor through fails the derived other-tenant example" do
    note = note("bypass always() do\n authorize_if(always())\n end")

    companion =
      compile!("{#{note}, :edit}", """
        example :edits do
          given note: {#{note}, body: "draft"}
          on :note
          input body: "final"
          expect %{body: "final"}
        end
      """)

    error =
      assert_raise ExUnit.AssertionError, fn -> run!(companion, "#{note}.edit/another_tenant") end

    assert error.message =~ "#{note}.edit/another_tenant"
  end

  @tag scenario: "verification/FR-014/S1"
  test "each state an action may not start from derives a refusal" do
    ticket = ticket("validate(attribute_equals(:status, :open))")
    companion = compile!("{#{ticket}, :close}", String.replace(@close, "__TICKET__", ticket))

    for state <- [:closed, :archived] do
      assert %{outcome: {:invalid, :status}} =
               Lagrange.Examples.Info.example(companion, :"from_#{state}")

      run!(companion, "#{ticket}.close/from_#{state}")
    end
  end

  @tag scenario: "verification/FR-014/S2"
  test "a dropped guard fails a derived refusal" do
    ticket = ticket("")
    companion = compile!("{#{ticket}, :close}", String.replace(@close, "__TICKET__", ticket))

    assert_raise ExUnit.AssertionError, fn -> run!(companion, "#{ticket}.close/from_closed") end
  end

  @tag scenario: "verification/FR-015/S1"
  test "a table row with a wrong outcome fails alone, named by its key and line" do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    ledger = inspect(Fixtures.fx("Ledger"))

    companion =
      compile!("{__FX__.Ledger, :withdraw}", """
        examples given: [ledger: {__FX__.Ledger, balance: 9}], on: :ledger do
          :takes_four, [input: [amount: 4], expect: %{balance: 5}] -> :ok
          :zero, [input: [amount: 0]] -> {:invalid, :amount}
          :wrong, [input: [amount: 2]] -> {:invalid, :amount}
        end
      """)

    run!(companion, "#{ledger}.withdraw/takes_four")
    run!(companion, "#{ledger}.withdraw/zero")

    error =
      assert_raise ExUnit.AssertionError, fn -> run!(companion, "#{ledger}.withdraw/wrong") end

    assert error.message =~ "#{ledger}.withdraw/wrong"

    lines =
      for name <- [:takes_four, :zero, :wrong],
          do: Fixtures.test_for(companion, "#{ledger}.withdraw/#{name}").tags.line

    assert lines == Enum.uniq(lines)
  end
end
