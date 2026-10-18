defmodule Axonn.Accounts.AdminUserListTest do
  @moduledoc """
  What the admin's user list reads (`admin-console/FR-006`), read as an operator reads it:

    * `organization_names` names every organization the person belongs to;
    * `last_signed_in_at` is the newest session's start, and it survives the
      session ending, whether by sign-out or by a lock;
    * reading 50 people costs the queries reading 5 does.

  The operator password flag is global, so the module is `async: false`.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Accounts.Token
  alias Axonn.Accounts.User
  alias Axonn.Operators
  alias Axonn.Operators.Totp
  alias Axonn.Platform.TestSupport.Generators

  @load [:organization_names, :last_signed_in_at]

  setup do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    Application.put_env(:axonn, :operator_password_auth?, true)
    on_exit(fn -> Application.put_env(:axonn, :operator_password_auth?, previous) end)
    %{operator: operator!()}
  end

  defp operator! do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    secret = Totp.new_secret()

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: "operator-horse-battery-staple",
        totp_secret: secret,
        totp_code: NimbleTOTP.verification_code(secret, time: System.os_time(:second) - 30)
      })
      |> Ash.update()

    operator
  end

  defp sign_in!(user, password) do
    strategy = AshAuthentication.Info.strategy!(User, :password)

    {:ok, signed_in} =
      AshAuthentication.Strategy.action(strategy, :sign_in, %{
        "email" => to_string(user.email),
        "password" => password
      })

    signed_in.__metadata__.token
  end

  defp read(ids, operator) do
    User
    |> Ash.Query.filter(id in ^ids)
    |> Ash.Query.load(@load)
    |> Ash.read!(actor: operator)
  end

  defp count_queries(fun) do
    handler = {__MODULE__, System.unique_integer([:positive])}
    test = self()

    :telemetry.attach(
      handler,
      [:axonn, :repo, :query],
      fn _event, _measurements, _metadata, _config ->
        if self() == test, do: send(test, {handler, :query})
      end,
      nil
    )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    count(handler, 0)
  end

  defp count(handler, n) do
    receive do
      {^handler, :query} -> count(handler, n + 1)
    after
      0 -> n
    end
  end

  @tag subject: "Axonn.Accounts.User/person-organizations-named-order"
  test "a person's organizations are named, in order",
       %{operator: operator} do
    {user, _password} = Generators.Accounts.confirmed_user()
    a = Generators.Tenancy.active_tenant()
    b = Generators.Tenancy.active_tenant()
    Generators.Accounts.membership(user, a)
    Generators.Accounts.membership(user, b)

    assert [row] = read([user.id], operator)
    assert row.organization_names == Enum.sort([a.name, b.name])
  end

  @tag subject: "Axonn.Accounts.User/last-sign-newest-session-start"
  test "the last sign-in is the newest session's start, and outlives its end",
       %{operator: operator} do
    {user, password} = Generators.Accounts.confirmed_user()
    {other, other_password} = Generators.Accounts.confirmed_user()

    before = DateTime.utc_now()
    token = sign_in!(user, password)
    sign_in!(other, other_password)

    assert [row] = read([user.id], operator)
    assert %DateTime{} = signed_in_at = row.last_signed_in_at
    assert DateTime.compare(signed_in_at, before) != :lt

    :ok = AshAuthentication.TokenResource.Actions.revoke(Token, token)
    assert [after_sign_out] = read([user.id], operator)
    assert after_sign_out.last_signed_in_at == signed_in_at

    {:ok, _locked} = Axonn.Accounts.lock_sign_in(user, "takeover", authorize?: false)

    assert [after_lock] = read([user.id], operator)
    assert after_lock.last_signed_in_at == signed_in_at
  end

  @tag subject: "Axonn.Accounts.User/50-costs-queries-5"
  test "reading 50 costs the queries reading 5 does", %{operator: operator} do
    users =
      for _ <- 1..50 do
        {user, _password} = Generators.Accounts.confirmed_user()
        Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())
        user
      end

    ids = Enum.map(users, & &1.id)

    small = count_queries(fn -> read(Enum.take(ids, 5), operator) end)
    large = count_queries(fn -> assert length(read(ids, operator)) == 50 end)

    assert large == small, "5 people took #{small} queries, 50 took #{large}"
  end
end
