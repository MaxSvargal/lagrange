defmodule Lagrange.Engine.SettleMessageTest do
  @moduledoc """
  A destination record and the sentence it came from never disagree
  (`agents/FR-237`).

  ## Why a property

  Which directives are pending when a boundary takes them, and which are
  still pending when a run is abandoned, is decided by the order the person
  talks and the run reaches boundaries in. `stream_data` generates that order;
  after every step, each directive that names a message must agree with it:
  `delivered_at` with `delivered`, `undelivered_at` with `undelivered`, and
  neither with `pending`.

  ## Why not `:real_schemas`

  Nothing here is about two connections. The claim is that the settle rides
  the destination's transaction, and one connection shows that as well as
  two: `"a refused settle rolls the delivery back"` is the case that would
  pass if it did not.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunDirective
  alias Lagrange.Engine.Test.Generators

  @tag subject: "Lagrange.Engine.Directives/every-directive-s-message-agrees"
  property "every directive's message agrees with it, whatever the order" do
    check all(
            steps <- list_of(step(), min_length: 1, max_length: 12),
            max_runs: 25
          ) do
      ctx = fixture()

      Enum.each(steps, fn step ->
        run_step(ctx, step)
        assert_agreement(ctx)
      end)
    end
  end

  describe "admitting a run" do
    @tag subject: "Lagrange.Engine.Directives/settles-sentence-started"
    test "🔒 settles the sentence that started it", %{} do
      ctx = fixture()
      message = message!(ctx, :brief)

      run = admit!(ctx, message_id: message.id)

      assert run.message_id == message.id
      assert reread(ctx, message).fate == :started
    end

    @tag subject: "Lagrange.Engine.Directives/starts-held-first-message"
    test "🔒 starts a held first message", %{} do
      ctx = fixture()
      message = message!(ctx, :brief)
      Engine.settle_message!(message, :held, ctx.scope)

      admit!(ctx, message_id: message.id)

      assert reread(ctx, message).fate == :started
    end

    @tag subject: "Lagrange.Engine.Directives/without-message-admits-always-did"
    test "🔒 without a message, admits as it always did", %{} do
      ctx = fixture()

      assert is_nil(admit!(ctx, []).message_id)
    end
  end

  describe "a refused settle" do
    @tag subject: "Lagrange.Engine.Directives/rolls-delivery-back-directive-stays"
    test "🔒 rolls the delivery back: the directive stays pending", %{} do
      ctx = fixture()
      message = message!(ctx, :role)
      {:ok, directive} = address(ctx, "already started", message.id)
      Engine.settle_message!(message, :started, ctx.scope)

      assert {:error, _} = deliver(ctx)

      assert [%RunDirective{id: id, delivered_at: nil}] =
               Engine.list_pending_directives!(ctx.run.id, ctx.scope)

      assert id == directive.id
      assert reread(ctx, message).fate == :started
    end

    @tag subject: "Lagrange.Engine.Directives/settle-already-made-not-refused"
    test "🔒 a settle already made is not refused on a retry", %{} do
      ctx = fixture()
      message = message!(ctx, :role)
      {:ok, directive} = address(ctx, "twice", message.id)

      Engine.settle_message!(message, :delivered, ctx.scope)

      assert {:ok, _} = Engine.mark_directive_delivered(directive, ctx.scope)
      assert reread(ctx, message).fate == :delivered
    end
  end

  # --- steps ---------------------------------------------------------------

  defp step do
    one_of([
      tuple({constant(:address), boolean()}),
      constant(:deliver),
      constant(:abandon)
    ])
  end

  # `with_message?` false is a directive addressed before this change, or by a
  # path that names no sentence: it must keep working and settle nothing.
  defp run_step(ctx, {:address, with_message?}) do
    message_id = if with_message?, do: message!(ctx, :role).id
    {:ok, _} = address(ctx, "a sentence", message_id)
  end

  defp run_step(ctx, :deliver), do: {:ok, _} = deliver(ctx)
  defp run_step(ctx, :abandon), do: {:ok, _} = Directives.abandon_pending(ctx.run.id, ctx.scope)

  defp assert_agreement(ctx) do
    for directive <- Engine.list_directives_for_run!(ctx.run.id, ctx.scope),
        directive.message_id != nil do
      fate = reread(ctx, %{id: directive.message_id}).fate

      expected =
        cond do
          directive.delivered_at -> :delivered
          directive.undelivered_at -> :undelivered
          true -> :pending
        end

      assert fate == expected,
             "directive #{directive.id} reads #{expected}, its message #{fate}"
    end
  end

  # --- helpers -------------------------------------------------------------

  defp fixture do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "settle")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "settle"}, scope: scope)
    ctx = %{tenant: tenant, scope: [scope: scope], thread: thread, project: project}
    Map.put(ctx, :run, admit!(ctx, []))
  end

  defp admit!(ctx, extra) do
    Engine.admit_run!(
      Map.merge(
        %{
          tenant_id: ctx.tenant.id,
          thread_id: ctx.thread.id,
          project_id: ctx.project.id,
          route: :echo,
          starting_stage: :say,
          instruction: "build the thing",
          environment_id: Ash.UUID.generate()
        },
        Map.new(extra)
      ),
      ctx.scope
    )
  end

  defp message!(ctx, kind) do
    Engine.send_message!(
      %{tenant_id: ctx.tenant.id, thread_id: ctx.thread.id, body: "words", addressee_kind: kind},
      ctx.scope
    )
  end

  defp address(ctx, body, message_id) do
    Engine.address_run_directive(
      %{run_id: ctx.run.id, role: :say, body: body, message_id: message_id},
      ctx.scope
    )
  end

  # The boundary's own transaction, so a refused settle has something to
  # roll back.
  defp deliver(ctx) do
    Events.transact([RunDirective], fn -> Directives.take_pending(ctx.run.id, ctx.scope) end)
    |> case do
      {:ok, {:ok, taken}} -> {:ok, taken}
      {:ok, {:error, reason}} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp reread(ctx, %{id: id}), do: Engine.get_message!(id, ctx.scope)
end
