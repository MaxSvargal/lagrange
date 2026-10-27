Code.require_file("../stand_up_the_admin_app/support/operators.exs", __DIR__)

defmodule Axonn.Promoted.PolishTheAdminConsole.StepUpThrottleTest do
  @moduledoc """
  `{#operators/FR-009/S1}` -- five wrong step-up codes lock the operator: a
  current code is then refused at step-up and at sign-in, and the log holds
  five refused step-ups and one lock.
  `{#operators/FR-009/S2}` -- sign-in failures and wrong step-up codes count
  toward the same lock.

  A wrong code is one five steps ahead: outside the accepted window, so wrong
  for this secret now. Operators come from the promoted
  `stand-up-the-admin-app` fixtures, made as a deployment makes them.
  """
  # Sync: app_env -- the operator password flag is global.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Promoted.StandUpTheAdminApp.StandUpAdmin.Operators

  setup do
    Operators.password_auth(true)
    {operator, password} = Operators.enrolled!()
    %{operator: Operators.load!(operator.email), password: password}
  end

  defp wrong_step_up(operator),
    do: Axonn.Operators.confirm_second_factor(operator, Operators.code(operator.email, 5))

  defp actions(operator_id), do: operator_id |> Operators.audit_of() |> Enum.map(& &1.action)

  describe "operators/FR-009/S1" do
    @describetag scenario: "operators/FR-009/S1"

    test "five wrong step-up codes lock the operator for 15 minutes", ctx do
      %{operator: operator, password: password} = ctx
      email = operator.email

      for _ <- 1..4, do: assert({:error, :invalid_code} = wrong_step_up(operator))
      assert {:error, :locked} = wrong_step_up(operator)

      locked = Operators.load!(email)
      assert DateTime.diff(locked.locked_until, DateTime.utc_now(), :second) > 14 * 60

      # The right code, at the step-up and at sign-in, while locked.
      assert {:error, :locked} =
               Axonn.Operators.confirm_second_factor(operator, Operators.code(email))

      assert {:error, _} = Operators.sign_in(email, password, Operators.code(email))

      actions = actions(operator.id)
      assert Enum.count(actions, &(&1 == "step_up_failed")) == 5
      assert Enum.count(actions, &(&1 == "locked")) == 1
    end

    @tag subject: "operators/FR-009/S1/lock-expires-and-right-code"
    test "the lock expires, and a right code then steps the operator up", ctx do
      operator = ctx.operator
      for _ <- 1..5, do: wrong_step_up(operator)

      Axonn.Platform.TestRepo.query!(
        "UPDATE operators SET locked_until = now() - interval '1 second' WHERE id = $1",
        [Ecto.UUID.dump!(operator.id)]
      )

      assert {:ok, _stepped_up} =
               Axonn.Operators.confirm_second_factor(operator, Operators.code(operator.email))
    end

    @tag subject: "operators/FR-009/S1/four-wrong-codes-and-right"
    test "four wrong codes and a right one reset the count", ctx do
      operator = ctx.operator
      for _ <- 1..4, do: wrong_step_up(operator)

      assert {:ok, _} =
               Axonn.Operators.confirm_second_factor(operator, Operators.code(operator.email))

      for _ <- 1..4, do: assert({:error, :invalid_code} = wrong_step_up(operator))
      assert Operators.load!(operator.email).locked_until == nil
    end
  end

  describe "operators/FR-009/S2" do
    @describetag scenario: "operators/FR-009/S2"

    test "three failed sign-ins and two wrong step-up codes lock the operator", ctx do
      %{operator: operator} = ctx
      email = operator.email

      for _ <- 1..3 do
        assert {:error, _} =
                 Operators.sign_in(email, "wrong-password-entirely", Operators.code(email))
      end

      assert {:error, :invalid_code} = wrong_step_up(operator)
      assert {:error, :locked} = wrong_step_up(operator)

      assert %DateTime{} = Operators.load!(email).locked_until
    end
  end
end
