defmodule Lagrange.Operators.OperatorConcurrencyTest do
  @moduledoc """
  The concurrency oracles of the operator rules:

    * 20 wrong sign-ins at once leave the operator locked, and the lock is
      set once (`operators/FR-007`);
    * callers provisioning the house tenant at once all get one row
      (`tenancy/FR-009`).
  """
  # Sync: shared_sandbox -- the :real_schemas sweep truncates every public table.
  use Lagrange.Platform.DataCase, async: false

  # Both oracles race writers at one row, which needs real connections: the
  # sandbox's single shared connection serialises them, and a lost update or
  # a second insert could not happen.
  @moduletag :real_schemas

  require Ash.Query

  alias Lagrange.Operators
  alias Lagrange.Operators.{AuditEvent, Operator, Totp}

  @password "operator-horse-battery-staple"

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_platform, operator_password_auth?: true)
  end

  defp enrolled_operator do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    secret = Totp.new_secret()

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: @password,
        totp_secret: secret,
        totp_code: NimbleTOTP.verification_code(secret, time: System.os_time(:second))
      })
      |> Ash.update()

    operator
  end

  defp wrong_sign_in(email) do
    Operator
    |> AshAuthentication.Info.strategy!(:password)
    |> AshAuthentication.Strategy.action(:sign_in, %{
      "email" => to_string(email),
      "password" => "wrong-password-entirely",
      "totp_code" => "000000"
    })
  end

  @tag subject: "Lagrange.Operators/20-concurrent-wrong-sign-ins"
  test "20 concurrent wrong sign-ins lock the operator once" do
    operator = enrolled_operator()

    results =
      1..20
      |> Task.async_stream(fn _ -> wrong_sign_in(operator.email) end,
        max_concurrency: 20,
        ordered: false
      )
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.all?(results, &match?({:error, _}, &1))

    operator = Ash.reload!(operator, authorize?: false)

    assert %DateTime{} = operator.locked_until
    assert DateTime.after?(operator.locked_until, DateTime.utc_now())
    assert operator.failed_sign_ins <= 4

    locks =
      AuditEvent
      |> Ash.Query.filter(operator_id == ^operator.id and action == "locked")
      |> Ash.count!(authorize?: false)

    assert locks == 1
  end

  @tag subject: "Lagrange.Operators/concurrent-provision-house-calls-return"
  test "concurrent :provision_house calls return one house tenant" do
    ids =
      1..8
      |> Task.async_stream(
        fn _ -> Lagrange.Tenancy.provision_house_tenant!(authorize?: false).id end,
        max_concurrency: 8
      )
      |> Enum.map(fn {:ok, id} -> id end)
      |> Enum.uniq()

    assert [_one] = ids

    houses =
      Lagrange.Tenancy.Tenant
      |> Ash.Query.filter(house? == true)
      |> Ash.count!(authorize?: false)

    assert houses == 1
  end
end
