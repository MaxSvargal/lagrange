Code.require_file("../stand_up_the_admin_app/support/operators.exs", __DIR__)

# Promoted from openspec/changes/audit-every-operator-read-and-refusal/contract/codeless_sign_in_is_a_failed_sign_in_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.AuditEveryOperatorReadAndRefusal.CodelessSignInIsAFailedSignInTest do
  @moduledoc """
  `operators/FR-018/S1` -- five password sign-ins that arrive without a code
  lock the operator, as five wrong codes do.
  `operators/FR-018/S2` -- each one leaves a `sign_in_failed` entry and is
  refused as a wrong code is; an unknown email without a code names nobody.

  The strategy's own action is driven, as the sign-in form's route drives it,
  with the code `nil` and with the key left out.
  """
  # Sync: app_env -- flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Promoted.StandUpTheAdminApp.StandUpAdmin.Operators

  setup do
    Operators.password_auth(true)
    :ok
  end

  defp codeless(email, password, :nil_code), do: Operators.sign_in(email, password, nil)

  defp codeless(email, password, :no_key) do
    strategy = AshAuthentication.Info.strategy!(Axonn.Operators.Operator, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password
    })
  end

  defp failures(operator_id),
    do: Enum.filter(Operators.audit_of(operator_id), &(&1.action == "sign_in_failed"))

  describe "operators/FR-018/S1" do
    @describetag scenario: "operators/FR-018/S1"

    for shape <- [:nil_code, :no_key] do
      test "five attempts with the code #{shape} lock the operator" do
        {operator, password} = Operators.enrolled!()
        email = operator.email

        for _ <- 1..5, do: assert({:error, _} = codeless(email, password, unquote(shape)))

        locked = Operators.load!(email)
        assert locked.locked_until, "five codeless sign-ins left the operator unlocked"
        assert DateTime.diff(locked.locked_until, DateTime.utc_now(), :second) > 14 * 60

        assert {:error, _} = Operators.sign_in(email, password, Operators.code(email))
      end
    end
  end

  describe "operators/FR-018/S2" do
    @describetag scenario: "operators/FR-018/S2"

    test "each attempt is audited and refused as a wrong code is" do
      {operator, password} = Operators.enrolled!()
      email = operator.email

      {:error, wrong_code} = Operators.sign_in(email, password, Operators.code(email, 5))
      {:error, no_code} = codeless(email, password, :nil_code)
      {:error, no_key} = codeless(email, password, :no_key)

      assert wrong_code.__struct__ == no_code.__struct__
      assert Exception.message(wrong_code) == Exception.message(no_code)
      assert wrong_code.__struct__ == no_key.__struct__
      assert Exception.message(wrong_code) == Exception.message(no_key)

      assert length(failures(operator.id)) == 3
    end

    @tag subject: "operators/FR-018/S2/unknown-email-without-code-counts"
    test "an unknown email without a code counts against nobody" do
      {operator, password} = Operators.enrolled!()
      before = length(failures(operator.id))

      assert {:error, _} = codeless(Operators.unique_email(), password, :nil_code)

      assert length(failures(operator.id)) == before
      assert Operators.load!(operator.email).failed_sign_ins == 0
    end
  end
end
