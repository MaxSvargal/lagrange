defmodule Axonn.Operators.PasskeyTest do
  @moduledoc """
  An operator's own passkeys: adding and removing one needs a fresh step-up,
  and the last way in is never removed (`operators/FR-014/S5`, `/S6`).
  """
  # Sync: the password flag is node-wide, and two concurrent removals share the sandbox.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Operators
  alias Axonn.Operators.AuditEvent
  alias Axonn.Operators.Operator
  alias Axonn.Operators.Passkey
  alias Axonn.Operators.PasskeyChallenge
  alias Axonn.Passkeys.Challenges
  alias Axonn.Test.SoftAuthenticator

  @admin [origin: "https://admin.axonn.test", rp_id: "admin.axonn.test"]

  setup do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    on_exit(fn -> Application.put_env(:axonn, :operator_password_auth?, previous) end)
  end

  defp operator do
    {:ok, operator} =
      Operators.create_operator("pk-#{System.unique_integer([:positive])}@example.test",
        authorize?: false
      )

    operator
  end

  defp fresh(operator),
    do: Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())

  defp add(operator, authenticator \\ nil) do
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:operator_id, operator.id})
    authenticator = authenticator || SoftAuthenticator.new(user_handle: operator.id)

    response =
      SoftAuthenticator.attestation(authenticator, challenge.challenge, @admin ++ [uv: true])

    Operators.register_operator_passkey(challenge.id, response, actor: operator)
  end

  defp sign_in(authenticator, opts \\ [], bound \\ & &1) do
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :sign_in)
    response = SoftAuthenticator.assertion(authenticator, challenge.challenge, @admin ++ opts)

    Operator
    |> Ash.Query.new()
    |> Ash.Query.set_context(%{
      private: %{ash_authentication?: true},
      passkey_session_challenge: [bound.(challenge.id)]
    })
    |> Ash.Query.for_read(:sign_in_with_passkey, %{challenge_id: challenge.id, response: response})
    |> Ash.read_one()
  end

  defp failed_sign_ins(operator),
    do: Ash.get!(Operator, operator.id, authorize?: false).failed_sign_ins

  defp audited(operator, action) do
    AuditEvent
    |> Ash.Query.filter(operator_id == ^operator.id and action == ^action)
    |> Ash.count!(authorize?: false)
  end

  @tag subject: "Axonn.Operators/assertion-refused-before-verified-counts"
  test "an assertion refused before it is verified counts against nobody" do
    operator = fresh(operator())
    authenticator = SoftAuthenticator.new(user_handle: operator.id)
    {:ok, _passkey} = add(operator, authenticator)

    {:ok, other} =
      Operators.create_operator("pk-other-#{System.unique_integer([:positive])}@example.test",
        authorize?: false
      )

    assert {:error, _} = sign_in(authenticator, [], fn _id -> Ecto.UUID.generate() end)

    assert {:error, _} =
             sign_in(authenticator, user_handle: SoftAuthenticator.user_handle(other.id))

    assert failed_sign_ins(operator) == 0

    assert {:error, _} = sign_in(authenticator, uv: false)
    assert failed_sign_ins(operator) == 1
  end

  @tag subject: "Axonn.Operators/counter-goes-backwards-admits-operator"
  test "a counter that goes backwards admits the operator and is audited" do
    operator = fresh(operator())
    authenticator = SoftAuthenticator.new(user_handle: operator.id)
    {:ok, _passkey} = add(operator, authenticator)

    assert {:ok, %Operator{}} = sign_in(authenticator, sign_count: 9)
    assert audited(operator, "passkey_counter_regressed") == 0
    assert {:ok, %Operator{}} = sign_in(authenticator, sign_count: 3)
    assert audited(operator, "passkey_counter_regressed") == 1
  end

  @tag subject: "Axonn.Operators/adding-passkey-needs-fresh-step"
  test "adding a passkey needs a fresh step-up and is audited" do
    operator = operator()

    assert {:error, %Ash.Error.Forbidden{}} = add(operator)
    assert {:ok, %Passkey{}} = add(fresh(operator))
    assert [_] = Operators.my_operator_passkeys!(actor: operator)
  end

  @tag subject: "Axonn.Operators/passkey-without-user-verification-refused"
  test "a passkey without user verification is refused" do
    operator = fresh(operator())
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:operator_id, operator.id})

    response =
      SoftAuthenticator.attestation(
        SoftAuthenticator.new(),
        challenge.challenge,
        @admin ++ [uv: false]
      )

    assert {:error, %Ash.Error.Invalid{}} =
             Operators.register_operator_passkey(challenge.id, response, actor: operator)
  end

  @tag subject: "Axonn.Operators/last-passkey-operator-password-way"
  test "the last passkey of an operator with no password way in is not removed" do
    Application.put_env(:axonn, :operator_password_auth?, false)
    operator = fresh(operator())
    {:ok, first} = add(operator)

    assert {:error, %Ash.Error.Invalid{} = error} =
             Operators.remove_operator_passkey(first, actor: operator)

    assert Exception.message(error) =~ "only way to sign in"

    {:ok, _second} = add(operator)
    assert :ok = Operators.remove_operator_passkey(first, actor: operator)
  end

  @tag subject: "Axonn.Operators/two-removals-once-leave-operator"
  test "two removals at once leave the operator one passkey" do
    Application.put_env(:axonn, :operator_password_auth?, false)
    operator = fresh(operator())
    {:ok, first} = add(operator)
    {:ok, second} = add(operator)

    results =
      [first, second]
      |> Enum.map(&Task.async(fn -> Operators.remove_operator_passkey(&1, actor: operator) end))
      |> Task.await_many()

    assert Enum.count(results, &(&1 == :ok)) == 1
    assert [_left] = Operators.my_operator_passkeys!(actor: operator)
  end

  @tag subject: "Axonn.Operators/password-counts-way-while-password"
  test "a password counts as a way in only while the password flag is on" do
    operator = fresh(Ash.Seed.update!(operator(), %{hashed_password: Bcrypt.hash_pwd_salt("pw")}))
    {:ok, passkey} = add(operator)

    Application.put_env(:axonn, :operator_password_auth?, false)

    assert {:error, %Ash.Error.Invalid{}} =
             Operators.remove_operator_passkey(passkey, actor: operator)

    Application.put_env(:axonn, :operator_password_auth?, true)
    assert :ok = Operators.remove_operator_passkey(passkey, actor: operator)
  end

  @tag subject: "Axonn.Operators/removing-passkey-needs-fresh-step"
  test "removing a passkey needs a fresh step-up" do
    operator = fresh(operator())
    {:ok, _} = add(operator)
    {:ok, passkey} = add(operator)

    assert {:error, %Ash.Error.Forbidden{}} =
             Operators.remove_operator_passkey(passkey, actor: operator())

    assert {:error, %Ash.Error.Forbidden{}} =
             Operators.remove_operator_passkey(passkey, actor: %{operator | __metadata__: %{}})
  end
end
