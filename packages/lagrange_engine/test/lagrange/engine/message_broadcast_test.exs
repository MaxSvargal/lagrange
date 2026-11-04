defmodule Lagrange.Engine.MessageBroadcastTest do
  @moduledoc "A message broadcasts on the PubSub named when it is sent."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Message

  @tag subject: "Lagrange.Engine.PubSubBroadcast.broadcast/3/reads-the-pubsub-at-the-broadcast"
  test "a sent message reaches a subscriber of the PubSub configured at run time" do
    name = Module.concat(__MODULE__, PubSub)
    start_supervised!({Phoenix.PubSub, name: name})
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{Lagrange.Engine => [pubsub: name]})

    tenant_id = Ash.UUID.generate()
    thread_id = Ash.UUID.generate()
    Phoenix.PubSub.subscribe(name, "studio:#{tenant_id}:conversation:#{thread_id}")

    Ash.Notifier.PubSub.notify(%Ash.Notifier.Notification{
      resource: Message,
      action: Ash.Resource.Info.action(Message, :send),
      data: %Message{id: Ash.UUID.generate(), tenant_id: tenant_id, thread_id: thread_id}
    })

    assert_receive {:message_changed, %{conversation_id: ^thread_id}}
  end
end
