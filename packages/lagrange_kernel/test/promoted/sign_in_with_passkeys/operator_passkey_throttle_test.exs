# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.SignInWithPasskeys.OperatorPasskeyThrottleTest do
  @moduledoc """
  `operators/FR-007/S3` and `S4`: passkey attempts count toward the operator
  lock exactly as password attempts do, through `Operator.sign_in_with_passkey`
  and the password strategy side by side.
  """
  # Sync: app_env -- flips the node-global operator password flag.
  use Lagrange.Platform.DataCase, async: false

  @moduletag app: :axonn

  alias Lagrange.Platform.TestSupport.Passkeys
  alias Lagrange.Platform.TestSupport.PasskeyOperators, as: Operators

  defp with_passkey! do
    Operators.password_auth(true)
    operator = Operators.password_enrolled!()
    soft = Passkeys.authenticator(operator.id)
    assert {:ok, _passkey} = Passkeys.register(:operator, Operators.stepped_up(operator), soft)
    {operator, soft}
  end

  defp failure(error) do
    if match?(%AshAuthentication.Errors.AuthenticationFailed{}, error),
      do: error,
      else: Enum.find_value(Map.get(error, :errors, []), &failure/1)
  end

  defp refusal_message(result) do
    error = Passkeys.refusal!(result)
    Exception.message(%{failure(error) | bread_crumbs: []})
  end

  describe "operators/FR-007/S3" do
    @tag subject: "operators/FR-007/S3"
    test "three password failures and two passkey failures lock the operator, a valid passkey included" do
      {operator, soft} = with_passkey!()

      assert Passkeys.admitted?(Passkeys.sign_in_with(:operator, soft), operator)
      assert Operators.load!(operator.email).failed_sign_ins == 0

      for _ <- 1..3 do
        Passkeys.refusal!(Operators.password_sign_in(operator.email, "not-the-operator-password"))
      end

      assert Operators.load!(operator.email).failed_sign_ins == 3

      forged = Passkeys.authenticator(operator.id, credential_id: soft.credential_id)
      Passkeys.refusal!(Passkeys.sign_in_with(:operator, forged))
      assert Operators.load!(operator.email).failed_sign_ins == 4

      Passkeys.refusal!(Passkeys.sign_in_with(:operator, soft, uv: false))

      locked = Operators.load!(operator.email)
      assert locked.locked_until, "five failures in a row left the operator unlocked"
      assert DateTime.compare(locked.locked_until, DateTime.utc_now()) == :gt

      Passkeys.refusal!(Passkeys.sign_in_with(:operator, soft))

      entries = Operators.audit_of(operator.id)

      passkey_failures =
        Enum.filter(entries, &(&1.action == "sign_in_failed" and Operators.passkey_entry?(&1)))

      password_failures =
        Enum.filter(
          entries,
          &(&1.action == "sign_in_failed" and not Operators.passkey_entry?(&1))
        )

      assert length(passkey_failures) >= 2
      assert length(password_failures) == 3
      assert Enum.any?(entries, &(&1.action == "locked"))

      Operators.expire_lock!(operator)
      assert Passkeys.admitted?(Passkeys.sign_in_with(:operator, soft), operator)
      assert Operators.load!(operator.email).failed_sign_ins == 0
    end
  end

  describe "operators/FR-007/S4" do
    @tag subject: "operators/FR-007/S4"
    test "five assertions for credentials no operator holds count against nobody and look like a password refusal" do
      {operator, soft} = with_passkey!()
      bystander = Operators.password_enrolled!()
      operators = [operator, bystander]
      counts = fn -> Enum.map(operators, &Operators.load!(&1.email).failed_sign_ins) end
      audit = fn -> Enum.map(operators, &length(Operators.audit_of(&1.id))) end

      password_message =
        refusal_message(Operators.password_sign_in(bystander.email, "not-the-operator-password"))

      before_counts = counts.()
      before_audit = audit.()
      assert before_counts == [0, 1]

      unknown = [
        Passkeys.authenticator(Ecto.UUID.generate()),
        Passkeys.authenticator(operator.id),
        Passkeys.authenticator(bystander.id),
        Passkeys.authenticator(operator.id, credential_id: :crypto.strong_rand_bytes(16)),
        Passkeys.authenticator(Ecto.UUID.generate())
      ]

      for stranger <- unknown do
        assert refusal_message(Passkeys.sign_in_with(:operator, stranger)) == password_message
      end

      assert counts.() == before_counts
      assert audit.() == before_audit
      assert Operators.load!(operator.email).locked_until == nil

      assert Passkeys.admitted?(Passkeys.sign_in_with(:operator, soft), operator)
    end
  end
end
