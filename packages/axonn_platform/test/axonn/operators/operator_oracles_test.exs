defmodule Axonn.Operators.OperatorOraclesTest do
  @moduledoc """
  The oracles of the operator rules: the
  properties the contract's example-based graders sample one point of.

    * an enrollment link works once, however many otherwise valid attempts
      follow it (`operators/FR-002/S2`);
    * a TOTP code is accepted only within one step of now and only after the
      last accepted step, and never twice (`operators/FR-006`);
    * the password flag refuses sign-in and enrollment when off;
    * no actor but an enabled `%Operator{}` reads across tenants through the
      operator bypass, whatever keys a forged map carries (`operators/FR-003`).

  The password flag is global, so the module is `async: false`.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false
  use ExUnitProperties

  alias Axonn.Engine.Thread
  alias Axonn.Operators
  alias Axonn.Operators.{Operator, SecondFactor, Totp}
  alias Axonn.TestSupport.Generators

  @password "operator-horse-battery-staple"

  setup do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    Application.put_env(:axonn, :operator_password_auth?, true)
    on_exit(fn -> Application.put_env(:axonn, :operator_password_auth?, previous) end)
  end

  defp create_operator do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    {operator, token}
  end

  defp code(secret, offset),
    do: NimbleTOTP.verification_code(secret, time: System.os_time(:second) + offset * 30)

  defp enroll(operator, token, secret, offset \\ -1) do
    operator
    |> Ash.Changeset.for_update(:enroll, %{
      token: token,
      password: @password,
      totp_secret: secret,
      totp_code: code(secret, offset)
    })
    |> Ash.update()
  end

  defp sign_in(email, code) do
    Operator
    |> AshAuthentication.Info.strategy!(:password)
    |> AshAuthentication.Strategy.action(:sign_in, %{
      "email" => to_string(email),
      "password" => @password,
      "totp_code" => code
    })
  end

  describe "an enrollment link works once" do
    property "of any run of otherwise valid attempts with one token, only the first enrolls" do
      check all(attempts <- integer(2..5), max_runs: 10) do
        {operator, token} = create_operator()

        outcomes =
          for _ <- 1..attempts do
            # A fresh secret and a code valid for it: only the spent token
            # can refuse the attempt.
            match?({:ok, _}, enroll(operator, token, Totp.new_secret()))
          end

        assert outcomes == [true | List.duplicate(false, attempts - 1)]
      end
    end
  end

  describe "a code is accepted within one step and only after the last" do
    property "Totp.verify accepts exactly the offsets -1..1 whose step is after last_step" do
      check all(
              offset <- integer(-3..3),
              last_offset <- one_of([constant(nil), integer(-3..3)])
            ) do
        secret = Totp.new_secret()
        # Mid-step, so no offset straddles a step boundary while it runs.
        now = Totp.step() * 30 + 15
        current = Totp.step(now)
        step = current + offset
        last_step = last_offset && current + last_offset
        code = NimbleTOTP.verification_code(secret, time: step * 30)

        expected =
          if offset in -1..1 and (is_nil(last_step) or step > last_step),
            do: {:ok, step},
            else: :error

        assert Totp.verify(secret, code, last_step, now) == expected
      end
    end

    property "a code accepted once is refused on every later use" do
      check all(offset <- integer(-1..1), reuses <- integer(1..3), max_runs: 10) do
        {operator, token} = create_operator()
        secret = Totp.new_secret()
        # Enroll with a code two steps back is outside the window, so enroll
        # at the window's floor and leave `offset` unspent unless it is -1.
        {:ok, operator} = enroll(operator, token, secret, -1)
        code = code(secret, offset)

        first = SecondFactor.accept(operator, code)

        later =
          for _ <- 1..reuses,
              do: SecondFactor.accept(Ash.reload!(operator, authorize?: false), code)

        # -1 was spent by the enrollment itself.
        if offset == -1, do: assert(first == :error), else: assert({:ok, _} = first)
        assert Enum.all?(later, &(&1 == :error))
      end
    end
  end

  describe "the password flag" do
    test "sign-in and enrollment work with the flag on and are refused with it off" do
      {operator, token} = create_operator()
      secret = Totp.new_secret()

      Application.put_env(:axonn, :operator_password_auth?, false)
      assert {:error, %Ash.Error.Forbidden{}} = enroll(operator, token, secret)

      Application.put_env(:axonn, :operator_password_auth?, true)
      assert {:ok, operator} = enroll(operator, token, secret)
      assert {:ok, _signed_in} = sign_in(operator.email, code(secret, 0))

      Application.put_env(:axonn, :operator_password_auth?, false)
      assert {:error, _refused} = sign_in(operator.email, code(secret, 1))
      # Refused before the code was checked, so the code is still unspent.
      assert Ash.reload!(operator, authorize?: false).totp_last_step == Totp.step()
    end
  end

  describe "only an enabled operator struct crosses tenants" do
    setup do
      %{
        a: thread_in(Generators.Tenancy.active_tenant()),
        b: thread_in(Generators.Tenancy.active_tenant())
      }
    end

    defp thread_in(tenant) do
      ash = [authorize?: false, context: %{tenant_id: tenant.id}]

      project =
        Axonn.Hosting.create_project!(tenant.id, "p-#{System.unique_integer([:positive])}", ash)

      Axonn.Engine.open_thread!(tenant.id, project.id, %{title: "t"}, ash)
    end

    defp forged_actor(operator) do
      base = operator |> Map.from_struct() |> Map.delete(:__meta__)

      gen all(
            operator? <- one_of([constant(:absent), boolean()]),
            operator_key <- one_of([constant(:absent), boolean()]),
            struct <- member_of([:absent, Operator, Axonn.Accounts.User, :other]),
            id <- member_of([:absent, :operator, :random])
          ) do
        base
        |> Map.put(:platform_admin?, false)
        |> put_unless_absent(:operator?, operator?)
        |> put_unless_absent(:operator, operator_key)
        |> put_unless_absent(:__struct__, struct_key(struct))
        |> put_id(id, operator)
      end
    end

    # `Operator` as `__struct__` makes the map match an `%Operator{}` pattern;
    # what it lacks is the metadata of a row read from the database.
    defp struct_key(:absent), do: :absent
    defp struct_key(:other), do: SomeOther.Struct
    defp struct_key(module), do: module

    defp put_unless_absent(map, _key, :absent), do: map
    defp put_unless_absent(map, key, value), do: Map.put(map, key, value)

    defp put_id(map, :absent, _operator), do: Map.delete(map, :id)
    defp put_id(map, :operator, operator), do: Map.put(map, :id, operator.id)
    defp put_id(map, :random, _operator), do: Map.put(map, :id, Ash.UUID.generate())

    defp read_ids(actor) do
      case Ash.read(Thread, actor: actor) do
        {:ok, rows} -> MapSet.new(rows, & &1.id)
        {:error, %Ash.Error.Forbidden{}} -> MapSet.new()
      end
    end

    property "every forged map is refused a cross-tenant read", ctx do
      {operator, _token} = create_operator()

      check all(actor <- forged_actor(operator), max_runs: 50) do
        ids = read_ids(actor)

        refute ctx.a.id in ids or ctx.b.id in ids,
               "read across tenants as #{inspect(Map.take(actor, [:operator?, :operator, :__struct__, :id]))}"
      end

      assert ctx.a.id in read_ids(operator) and ctx.b.id in read_ids(operator)
    end
  end
end
