defmodule Lagrange.Hosting.HostRequestBroadcastTest do
  @moduledoc "A host request broadcasts on the PubSub named when it is sent."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.HostRequest

  @tag subject: "Lagrange.Hosting.PubSubBroadcast.broadcast/3/reads-the-pubsub-at-the-broadcast"
  test "a created request reaches a subscriber of the PubSub configured at run time" do
    name = Module.concat(__MODULE__, PubSub)
    start_supervised!({Phoenix.PubSub, name: name})
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{Lagrange.Platform => [pubsub: name]})

    project_ref = Ash.UUID.generate()
    Phoenix.PubSub.subscribe(name, "host_requests:#{project_ref}")

    Ash.Notifier.PubSub.notify(%Ash.Notifier.Notification{
      resource: HostRequest,
      action: Ash.Resource.Info.action(HostRequest, :record),
      data: %HostRequest{project_ref: project_ref}
    })

    assert_receive %Ash.Notifier.Notification{data: %{project_ref: ^project_ref}}
  end
end
