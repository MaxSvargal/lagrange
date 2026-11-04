defmodule Lagrange.Engine.DirectiveWithdrawRaceTest do
  @moduledoc """
  A progress answer's withdrawal and a boundary released together: exactly
  one wins, and the message's fate says which.

  `:real_schemas` for `Lagrange.Engine.DirectiveExactlyOnceTest`'s reason: a
  row lock is only contended across two connections.
  """
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use Lagrange.Engine.Test.DataCase, async: false

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  @moduletag :committing
  @moduletag timeout: 300_000

  alias Lagrange.Engine
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.Test.Generators

  @rounds 100

  @tag subject: "Lagrange.Engine.Directives/withdrawal-racing-boundary-sets-exactly"
  test "a withdrawal racing a boundary sets exactly one stamp, 100 times" do
    ctx = fixture()

    outcomes =
      for _round <- 1..@rounds do
        message =
          Engine.send_message!(
            %{
              tenant_id: ctx.tenant_id,
              thread_id: ctx.thread.id,
              body: "how's it going?",
              addressee_kind: :role,
              run_id: ctx.run.id,
              role: :say
            },
            ctx.scope
          )

        {:ok, directive} =
          Directives.address(
            ctx.run.id,
            :say,
            message.body,
            Keyword.put(ctx.scope, :message_id, message.id)
          )

        parent = self()

        tasks =
          for side <- [:withdraw, :boundary] do
            Task.async(fn ->
              :ok = Ecto.Adapters.SQL.Sandbox.checkout(Lagrange.Platform.TestRepo, sandbox: false)
              send(parent, {:ready, self()})

              receive do
                :go -> :ok
              end

              race(side, ctx, directive.id)
            end)
          end

        for _ <- tasks, do: assert_receive({:ready, _pid}, 5_000)
        Enum.each(tasks, &send(&1.pid, :go))
        Enum.each(tasks, &Task.await(&1, 30_000))

        row = Engine.get_run_directive!(directive.id, ctx.scope)
        fate = Engine.get_message!(message.id, ctx.scope).fate

        stamps = Enum.reject([row.withdrawn_at, row.delivered_at], &is_nil/1)
        assert length(stamps) == 1, "withdrawn_at and delivered_at: #{inspect(stamps)}"

        cond do
          row.withdrawn_at -> assert fate == :answered
          row.delivered_at -> assert fate == :delivered
        end

        if row.withdrawn_at, do: :withdrawn, else: :delivered
      end

    cleanup(ctx)
    assert :withdrawn in outcomes or :delivered in outcomes
  end

  defp race(:withdraw, ctx, id), do: {:ok, _} = Directives.withdraw(id, ctx.scope)

  defp race(:boundary, ctx, _id),
    do: {:ok, _} = Directives.deliver(ctx.run.id, ctx.scope, &{:ok, &1})

  defp fixture do
    tenant_id = LagrangeTestKit.Database.committing_tenant(Lagrange.Platform.TestRepo)
    scope = tenant_opts(tenant_id)

    project = Generators.project(owner_ref: tenant_id, name: "directive-withdraw")
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "withdraw"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          starting_stage: :say,
          instruction: "build the thing"
        },
        scope
      )

    %{tenant_id: tenant_id, run: run, thread: thread, project: project, scope: scope}
  end

  defp cleanup(ctx) do
    for {table, id} <- [
          {"engine_run_directives", {:run_id, ctx.run.id}},
          {"engine_messages", {:thread_id, ctx.thread.id}},
          {"engine_artifacts", {:run_id, ctx.run.id}},
          {"engine_run_events", {:run_id, ctx.run.id}},
          {"engine_runs", {:id, ctx.run.id}},
          {"engine_threads", {:id, ctx.thread.id}},
          {"hosting_projects", {:id, ctx.project.id}}
        ] do
      {column, value} = id
      Repo.query!("delete from #{table} where #{column} = $1", [Ecto.UUID.dump!(value)])
    end
  end
end
