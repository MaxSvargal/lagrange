# A scenario test stops running the day its change is archived.


defmodule Lagrange.Promoted.SignInWithPasskeys.OperatorPasskeyStepUpTest do
  @moduledoc """
  `operators/FR-008/S2` and `S3`: a passkey step-up through
  `Lagrange.Operators.confirm_second_factor(operator, {:passkey, challenge_id,
  response})`, judged by a sensitive action's own policy:
  `Lagrange.Accounts.lock_sign_in/3`.
  """
  # Sync: app_env -- flips the node-global operator password flag.
  use Lagrange.Platform.DataCase, async: false

  @moduletag app: :axonn

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Passkeys
  alias Lagrange.Platform.TestSupport.PasskeyOperators, as: Operators

  defp operator_with_passkey! do
    operator = Operators.password_enrolled!()
    soft = Passkeys.authenticator(operator.id)
    assert {:ok, _passkey} = Passkeys.register(:operator, Operators.stepped_up(operator), soft)
    {Operators.load!(operator.email), soft}
  end

  defp step_up(operator, soft, opts \\ []) do
    challenge = Passkeys.issue!(:operator, :step_up, Keyword.get(opts, :issued_to, operator).id)

    response =
      Passkeys.assertion(:operator, soft, challenge.challenge, Keyword.delete(opts, :issued_to))

    Lagrange.Operators.confirm_second_factor(operator, {:passkey, challenge.id, response})
  end

  defp lock(actor) do
    {customer, _password} = Generators.Accounts.confirmed_user()
    Lagrange.Accounts.lock_sign_in(customer, "contract: sensitive action", actor: actor)
  end

  setup do
    Operators.password_auth(true)
    :ok
  end

  describe "operators/FR-008/S2" do
    @tag subject: "Lagrange.Operators/step-up-with-operator-own"
    test "a step-up with the operator's own passkey allows a sensitive action" do
      {operator, soft} = operator_with_passkey!()

      assert {:error, %Ash.Error.Forbidden{}} = lock(operator)
      assert {:error, %Ash.Error.Forbidden{}} = lock(Operators.stepped_up(operator, 11))

      assert {:ok, stepped} = step_up(operator, soft)
      assert %DateTime{} = stepped.__metadata__[:stepped_up_at]
      assert {:ok, _locked} = lock(stepped)
    end

    @tag subject: "Lagrange.Operators/unverified-assertion-confirms-nothing"
    test "an unverified assertion confirms nothing" do
      {operator, soft} = operator_with_passkey!()

      assert {:error, _} = step_up(operator, soft, uv: false)
      assert {:error, %Ash.Error.Forbidden{}} = lock(operator)

      assert {:ok, stepped} = step_up(operator, soft)
      assert {:ok, _locked} = lock(stepped)
    end
  end

  describe "operators/FR-008/S3" do
    @tag subject: "Lagrange.Operators/another-operator-passkey-confirms-no"
    test "another operator's passkey confirms no step-up, and the action stays refused" do
      {signed_in, own} = operator_with_passkey!()
      {other, theirs} = operator_with_passkey!()

      assert {:error, _} = step_up(signed_in, theirs)
      assert {:error, _} = step_up(signed_in, theirs, issued_to: other)
      assert {:error, %Ash.Error.Forbidden{}} = lock(signed_in)

      assert {:ok, stepped} = step_up(signed_in, own)
      assert {:ok, _locked} = lock(stepped)
    end
  end
end
