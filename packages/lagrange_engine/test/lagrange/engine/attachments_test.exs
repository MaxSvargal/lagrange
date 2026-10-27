defmodule Lagrange.Engine.AttachmentsTest do
  @moduledoc """
  A launch carries the files of the sentences it delivers, on a resumed
  session too, and its run's opening files only on a fresh one.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: BUG-027 -- files sent to a running or paused run reach the model

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Attachments
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "attachments")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "attachments"}, scope: scope)
    %{tenant: tenant, scope: scope, thread: thread}
  end

  @tag subject: "Lagrange.Engine.Attachments/resumed-session-carries-steer-files"
  test "a resumed launch carries the steer's files and not the opening message's", ctx do
    opening = message!(ctx, "the opening message", [file("b1", "sketch.png")])
    steer = message!(ctx, "make it blue", [file("s1", "swatch.png")])
    run = %{message_id: opening.id}

    resumed = Attachments.put([resume_session_id: "s"], run, [steer.id])
    assert {tenant_id, [%{"id" => "s1"}]} = resumed[:reference_attachments]

    assert tenant_id == ctx.tenant.id

    assert {_tenant, [%{"id" => "b1"}, %{"id" => "s1"}]} =
             Attachments.put([], run, [steer.id, nil])[:reference_attachments]

    assert Attachments.put([resume_session_id: "s"], run, []) == [resume_session_id: "s"]
  end

  defp file(id, name), do: %{"id" => id, "filename" => name, "media_type" => "image/png"}

  defp message!(ctx, body, attachments) do
    Engine.send_message!(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: ctx.thread.id,
        body: body,
        addressee_kind: :brief,
        options: %{"attachments" => attachments}
      },
      scope: ctx.scope
    )
  end
end
