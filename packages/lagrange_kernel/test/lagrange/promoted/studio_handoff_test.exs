defmodule Lagrange.Promoted.EditTemplatesInTheStudio.StudioHandoffTest do
  @moduledoc """
  `operators/FR-011/S1` -- a handoff lets in the operator's studio account,
  bound to the house tenant and the template.
  `operators/FR-011/S2` -- a handoff works once; an expired or forged one
  lets no one in.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Operators

  defp operator do
    email = "handoff-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    operator
  end

  defp account(operator) do
    {:ok, account} = Accounts.operator_account(operator.id, authorize?: false)
    account
  end

  defp token(operator, template_id) do
    {:ok, url} = Operators.studio_handoff(operator, template_id)
    [_origin, token] = String.split(url, "/operator-handoff/", parts: 2)
    token
  end

  @tag scenario: "operators/FR-011/S1"
  @tag subject: "operators/FR-011/S1/a-handoff-lets-in-the-studio-account"
  test "a fresh handoff lets in the studio account for the template, in the house tenant" do
    operator = operator()
    template_id = Ash.UUID.generate()

    assert {:ok, %{account: account, operator: handed, template_id: ^template_id}} =
             Operators.consume_studio_handoff(token(operator, template_id))

    assert account.id == account(operator).id
    assert handed.id == operator.id
    assert handed.house_tenant_id == operator.house_tenant_id
    assert is_binary(account.__metadata__.token)
  end

  @tag scenario: "operators/FR-011/S2"
  @tag subject: "operators/FR-011/S2/a-spent-handoff-is-refused"
  test "a spent handoff is refused" do
    token = token(operator(), Ash.UUID.generate())

    assert {:ok, _handed} = Operators.consume_studio_handoff(token)
    assert Operators.consume_studio_handoff(token) == {:error, :refused}
  end

  @tag scenario: "operators/FR-011/S2"
  @tag subject: "operators/FR-011/S2/an-expired-or-forged-handoff-is-refused"
  test "an expired or forged handoff is refused" do
    {:ok, expired, _claims} =
      AshAuthentication.Jwt.token_for_user(
        account(operator()),
        %{"purpose" => "operator_handoff", "template_id" => Ash.UUID.generate()},
        token_lifetime: {0, :seconds}
      )

    for token <- [expired, "not-a-token"] do
      assert Operators.consume_studio_handoff(token) == {:error, :refused}
    end
  end
end
