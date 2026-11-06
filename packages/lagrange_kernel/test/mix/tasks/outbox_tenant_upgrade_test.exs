defmodule Mix.Tasks.OutboxTenantUpgradeTest do
  @moduledoc """
  The kernel upgrader names each product call of `Lagrange.Outbox.recorded?/2`,
  which raises for an effect the outbox holds per tenant (`platform/FR-140`).
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # protects: platform/FR-140 -- a product learns each place it asks the outbox without a tenant

  import Igniter.Test, only: [test_project: 1]

  @caller """
  defmodule Test.Mailer do
    alias Lagrange.Outbox

    def sent?(key), do: Outbox.recorded?(:invite_mail, key)
    def sent?(key, tenant_id), do: Lagrange.Outbox.recorded?(:invite_mail, key, tenant_id)

    def built?(key),
      do: Lagrange.Outbox.recorded?("build", key)
  end
  """

  @quiet """
  defmodule Test.Quiet do
    def sent?(key, tenant_id), do: Lagrange.Outbox.recorded?(:invite_mail, key, tenant_id)
  end
  """

  @outbox """
  defmodule Test.Outbox do
    @behaviour Lagrange.Resource.Effects.Outbox

    def record(_entry), do: {:ok, :recorded}

    def recorded?(_effect, _key), do: false

    def run_due, do: :ok
  end
  """

  @current_outbox """
  defmodule Test.CurrentOutbox do
    @behaviour Lagrange.Resource.Effects.Outbox

    def recorded?(_effect, _key, _tenant_id), do: false
  end
  """

  defp upgrade(files) do
    [files: files]
    |> test_project()
    |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
  end

  # As Igniter prints them: it keeps the newest first.
  defp recorded_notices(igniter),
    do: igniter.notices |> Enum.reverse() |> Enum.filter(&(&1 =~ "recorded?/2"))

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/names-outbox-checks-without-a-tenant"
  test "each call of recorded?/2 gets its own notice naming its file and line" do
    igniter = upgrade(%{"lib/test/mailer.ex" => @caller})

    assert [first, second] = recorded_notices(igniter)
    assert first =~ "lib/test/mailer.ex:4"
    assert second =~ "lib/test/mailer.ex:8"
    assert first =~ "recorded?(effect, key, tenant_id)"

    assert igniter.rewrite
           |> Rewrite.source!("lib/test/mailer.ex")
           |> Rewrite.Source.get(:content) ==
             @caller
  end

  @tag subject: "Lagrange.Product.Upgrade.notice_callbacks/3/names-an-outbox-on-the-old-callback"
  test "an outbox implementing recorded?/2 gets a notice at its definition" do
    igniter =
      upgrade(%{"lib/test/outbox.ex" => @outbox, "lib/test/current_outbox.ex" => @current_outbox})

    assert [notice] = Enum.filter(igniter.notices, &(&1 =~ "implements"))

    assert notice =~
             "lib/test/outbox.ex:6 implements Lagrange.Resource.Effects.Outbox.recorded?/2"

    assert notice =~ "recorded?(effect, key, tenant_id)"
  end

  @tag subject: "Lagrange.Product.Upgrade.notice_calls/3/quiet-without-a-call"
  test "a product that always passes the tenant gets no notice" do
    assert recorded_notices(upgrade(%{"lib/test/quiet.ex" => @quiet})) == []
  end
end
