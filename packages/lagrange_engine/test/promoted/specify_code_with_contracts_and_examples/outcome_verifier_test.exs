unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.OutcomeVerifierTest do
  @moduledoc """
  `verification/FR-002`: a companion refuses to compile while a declared
  outcome, a branch arm, a compensation or a required actor kind has no
  example, and compiles once each has one.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp companion(subject, examples) do
    source = """
    defmodule #{Fixtures.unique("VerifierExamples")} do
      use Lagrange.Examples, for: #{subject}, register: false

    #{examples}
    end
    """

    Fixtures.compile(source)
  end

  @ok_withdrawal """
    example :withdraws do
      given ledger: {__FX__.Ledger, balance: 9}
      on :ledger
      input amount: 4
      expect %{balance: 5}
    end
  """

  @tag scenario: "verification/FR-002/S1"
  @tag subject: "verification/FR-002/S1/a-declared-outcome-with-no-example-refuses"
  test "a declared outcome with no example refuses compile, naming the outcome" do
    assert {:ok, _} = Fixtures.ensure(:ledger)

    assert {:error, message} = companion("{__FX__.Ledger, :withdraw}", @ok_withdrawal)
    assert message =~ "invalid"
    assert message =~ "amount"

    assert {:ok, _} =
             companion("{__FX__.Ledger, :withdraw}", """
             #{@ok_withdrawal}
               example :zero do
                 given ledger: {__FX__.Ledger, balance: 9}
                 on :ledger
                 input amount: 0
                 outcome {:invalid, :amount}
               end
             """)
  end

  @tag scenario: "verification/FR-002/S2"
  @tag subject: "verification/FR-002/S2/a-missing-branch-arm-and-a-never"
  test "a missing branch arm and a never-exercised compensation refuse compile" do
    assert {:ok, _} = Fixtures.ensure(:flows)

    large = """
      example :big do
        input %{"n" => 9}
        outcome :large
      end
    """

    assert {:error, arm} = companion("{__FX__.Flows.Branchy, :size}", large)
    assert arm =~ "small"

    assert {:ok, _} =
             companion("{__FX__.Flows.Branchy, :size}", """
             #{large}
               example :little do
                 input %{"n" => 2}
                 outcome :small
               end
             """)

    ran = """
      example :marks do
        input %{"n" => 2}
      end
    """

    assert {:error, compensation} = companion("{__FX__.Flows.Branchy, :small}", ran)
    assert compensation =~ "compensat"

    assert {:ok, _} =
             companion("{__FX__.Flows.Branchy, :small}", """
             #{ran}
               example :undone do
                 input %{"n" => 2}
                 outcome :compensated
               end
             """)
  end

  @tag scenario: "verification/FR-002/S3"
  @tag subject: "verification/FR-002/S3/a-tenant-isolated-action-with-no-other"
  test "a tenant-isolated action with no other-tenant example refuses compile" do
    assert {:ok, _} = Fixtures.ensure(:note)

    member = """
      example :edits do
        given note: {__FX__.Note, body: "draft"}
        actor :platform_admin
        on :note
        input body: "final"
        expect %{body: "final"}
      end
    """

    assert {:error, message} = companion("{__FX__.Note, :edit}", member)
    assert message =~ "other_tenant"

    assert {:ok, _} =
             companion("{__FX__.Note, :edit}", """
             #{member}
               example :stranger do
                 given note: {__FX__.Note, body: "draft"}
                 actor :other_tenant
                 on :note
                 input body: "taken"
                 outcome :forbidden
               end
             """)
  end
end
