defmodule Lagrange.Integrations.MissingTest do
  @moduledoc """
  `platform/FR-363/S1` to `S3`: a need no active connection meets answers
  the declared providers whose stated features and currencies meet it.
  """
  # protects: missing/2 offers only providers that meet the need, and nothing once met
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    Req.Test.stub(Integrations, &Req.Test.json(&1, %{"id" => "ok"}))
    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  @rubles %{direction: :payments, features: [:one_time], currency: "RUB"}

  defp connect(scope, provider) do
    %{provider: provider, name: "Payments", credentials: %{password: "sk"}}
    |> Integrations.create_connection!(scope: scope)
    |> Integrations.activate!(scope: scope)
  end

  @tag scenario: "platform/FR-363/S1"
  test "rubles need a ruble provider", %{tenant: tenant} do
    assert [%{need: @rubles, offered: offered}] = Integrations.missing(tenant.id, [@rubles])
    assert :tochka in offered
    assert :ruble_pay in offered
    refute :dollar_pay in offered
    refute :fake_payments in offered
  end

  @tag scenario: "platform/FR-363/S2"
  test "a met need answers nothing", %{tenant: tenant, scope: scope} do
    connect(scope, :ruble_pay)
    assert [] = Integrations.missing(tenant.id, [@rubles])
  end

  @tag scenario: "platform/FR-363/S3"
  test "a recurring need skips one-time providers", %{tenant: tenant, scope: scope} do
    connect(scope, :ruble_pay)
    need = %{direction: :payments, features: [:recurring], currency: nil}

    assert [%{need: ^need, offered: offered}] = Integrations.missing(tenant.id, [need])
    assert :stripe in offered
    refute :ruble_pay in offered
    refute :fake_payments in offered
  end
end
