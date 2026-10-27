defmodule Lagrange.Engine.MessageTest do
  @moduledoc """
  The fate a sentence can be settled to, and who may read it (`agents/FR-237`).

  ## What this file is pinning

  The row's own rules, not the routing. That a destination settles its
  message in the same transaction is graded where the destination is; here it
  is that the machine refuses every move D2 does not list, that the two moves
  undoing something the person saw need their one caller, and that a refused
  move leaves the row as it was.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @allowed [
    pending: [:delivered, :undelivered, :absorbed, :handed_back, :held, :started, :answered],
    held: [:started, :handed_back, :pending],
    absorbed: [:handed_back],
    answered: [:pending]
  ]
  @restricted %{
    {:absorbed, :handed_back} => :withdraw,
    {:held, :pending} => :send_now,
    {:answered, :pending} => :send_anyway
  }

  setup do
    Map.put(world(), :foreign, world())
  end

  describe "every move D2 lists succeeds" do
    for {from, tos} <- @allowed, to <- tos do
      @from from
      @to to

      @tag subject: "Lagrange.Engine.Message/every-move-d2-lists-succeeds"
      test "🔒 #{from} -> #{to}", ctx do
        message = at(ctx, @from)
        caller = Map.get(@restricted, {@from, @to})

        settled = settle!(ctx, message, @to, caller)

        assert settled.fate == @to
        refute is_nil(settled.settled_at)
      end
    end
  end

  describe "a move D2 does not list is refused, and the row is unchanged" do
    for {from, to} <- [
          delivered: :pending,
          started: :held,
          absorbed: :delivered,
          undelivered: :delivered,
          handed_back: :pending,
          answered: :delivered,
          pending: :pending
        ] do
      @from from
      @to to

      @tag subject: "Lagrange.Engine.Message/a-move-d2-does-not"
      test "🔒 #{from} -> #{to}", ctx do
        message = at(ctx, @from)

        assert {:error, _} = Engine.settle_message(message, @to, scope: ctx.scope)
        assert reread(ctx, message).fate == @from
      end
    end
  end

  describe "a move that undoes what the person saw needs its one caller" do
    for {{from, to}, caller} <- @restricted do
      @from from
      @to to
      @caller caller

      @tag subject: "Lagrange.Engine/#{from}-#{to}-only-#{caller}"
      test "🔒 #{from} -> #{to} only as #{caller}", ctx do
        message = at(ctx, @from)

        assert {:error, _} = Engine.settle_message(message, @to, scope: ctx.scope)

        assert {:error, _} =
                 Engine.settle_message(message, @to,
                   scope: ctx.scope,
                   context: %{settled_by: :someone_else}
                 )

        assert reread(ctx, message).fate == @from
        assert settle!(ctx, message, @to, @caller).fate == @to
      end
    end
  end

  describe "a new message" do
    @tag subject: "Lagrange.Engine/born-pending-words-typed"
    test "🔒 is born pending, with the words as typed", ctx do
      message = send!(ctx, "  make the header smaller  ")

      assert message.fate == :pending
      assert message.body == "  make the header smaller  "
      assert is_nil(message.settled_at)
    end

    @tag subject: "Lagrange.Engine/held-messages-read-oldest-first"
    test "🔒 held messages read oldest first, and only held ones", ctx do
      first = at(ctx, :held)
      _pending = send!(ctx, "not held")
      second = at(ctx, :held)
      _started = at(ctx, :started)

      assert ctx.thread.id
             |> Engine.list_held_messages!(scope: ctx.scope)
             |> Enum.map(& &1.id) == [first.id, second.id]
    end
  end

  describe "another tenant" do
    @tag subject: "Lagrange.Engine/reads-none-conversation-s-sentences"
    test "🔒 reads none of a conversation's sentences", ctx do
      message = send!(ctx, "mine")

      assert [_] = Engine.list_messages_for_thread!(ctx.thread.id, scope: ctx.scope)
      assert {:ok, []} = Engine.list_messages_for_thread(ctx.thread.id, scope: ctx.foreign.scope)
      assert {:error, _} = Engine.settle_message(message, :delivered, scope: ctx.foreign.scope)
    end

    @tag subject: "Lagrange.Engine/cannot-record-sentence-conversation-does"
    test "🔒 cannot record a sentence on a conversation it does not own", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               Engine.send_message(
                 %{
                   tenant_id: ctx.foreign.tenant.id,
                   thread_id: ctx.thread.id,
                   body: "not mine",
                   addressee_kind: :brief
                 },
                 scope: ctx.foreign.scope
               )
    end
  end

  # --- helpers -------------------------------------------------------------

  defp world do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "messages")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "messages"}, scope: scope)
    %{tenant: tenant, scope: scope, thread: thread}
  end

  defp send!(ctx, body) do
    Engine.send_message!(
      %{tenant_id: ctx.tenant.id, thread_id: ctx.thread.id, body: body, addressee_kind: :brief},
      scope: ctx.scope
    )
  end

  # A message at `fate`, reached only through moves D2 allows.
  defp at(ctx, :pending), do: send!(ctx, "a sentence")
  defp at(ctx, :held), do: settle!(ctx, at(ctx, :pending), :held, nil)
  defp at(ctx, fate), do: settle!(ctx, at(ctx, :pending), fate, nil)

  defp settle!(ctx, message, fate, nil),
    do: Engine.settle_message!(message, fate, scope: ctx.scope)

  defp settle!(ctx, message, fate, caller) do
    Engine.settle_message!(message, fate, scope: ctx.scope, context: %{settled_by: caller})
  end

  defp reread(ctx, message), do: Engine.get_message!(message.id, scope: ctx.scope)
end
