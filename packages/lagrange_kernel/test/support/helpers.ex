defmodule Lagrange.Platform.TestSupport.Helpers do
  @moduledoc "Helpers the platform's tests share."

  import ExUnit.Callbacks, only: [on_exit: 1]

  require Ash.Query

  alias Lagrange.Metering
  alias Lagrange.Tenancy.Tenant

  def gaps(ctx) do
    Metering.AccountingGap
    |> Ash.Query.filter(tenant_ref == ^ctx.tenant.id)
    |> Ash.read!(actor: ctx.admin)
  end

  def records(ctx) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^ctx.run.id)
    |> Ash.Query.sort(unit: :asc)
    |> Ash.read!(actor: ctx.admin)
  end

  def git(root, args) do
    {output, _status} =
      System.cmd("git", args,
        cd: root,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_CONFIG_NOSYSTEM", "1"}
        ],
        stderr_to_stdout: true
      )

    output
  end

  def reload(record), do: Ash.get!(record.__struct__, record.id, authorize?: false)

  def stored_tenant(id) do
    Tenant
    |> Ash.Query.filter(id == ^id)
    |> Ash.read_one!(authorize?: false)
  end

  def tenant_schema_count do
    {:ok, %{rows: [[count]]}} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        "SELECT count(*) FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'",
        []
      )

    count
  end

  def flush do
    _discarded = mailbox()
    :ok
  end

  def mailbox, do: mailbox([]) |> Enum.reverse()

  def mailbox(collected) do
    receive do
      {:email, email} -> mailbox([email | collected])
    after
      0 -> collected
    end
  end

  def restart_oban do
    case Supervisor.restart_child(Lagrange.Platform.TestSupervisor, Oban) do
      {:ok, _pid} -> :ok
      {:error, :running} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end
  end

  def without_oban! do
    :ok = Supervisor.terminate_child(Lagrange.Platform.TestSupervisor, Oban)
    on_exit(fn -> restart_oban() end)
    :ok
  end
end
