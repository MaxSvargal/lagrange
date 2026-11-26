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
    owner_ref = Ash.UUID.generate()
    Phoenix.PubSub.subscribe(name, Lagrange.Hosting.host_requests_topic(owner_ref, project_ref))

    Ash.Notifier.PubSub.notify(%Ash.Notifier.Notification{
      resource: HostRequest,
      action: Ash.Resource.Info.action(HostRequest, :record),
      data: %HostRequest{owner_ref: owner_ref, project_ref: project_ref}
    })

    assert_receive %Ash.Notifier.Notification{data: %{project_ref: ^project_ref}}
  end

  @tag scenario: "engine/FR-618/S4"
  test "a project's request under another tenant is not heard by this tenant's subscriber" do
    name = Module.concat(__MODULE__, OtherTenantPubSub)
    start_supervised!({Phoenix.PubSub, name: name})
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{Lagrange.Platform => [pubsub: name]})

    project_ref = Ash.UUID.generate()
    owner_ref = Ash.UUID.generate()
    other_ref = Ash.UUID.generate()
    Phoenix.PubSub.subscribe(name, Lagrange.Hosting.host_requests_topic(other_ref, project_ref))

    Ash.Notifier.PubSub.notify(%Ash.Notifier.Notification{
      resource: HostRequest,
      action: Ash.Resource.Info.action(HostRequest, :record),
      data: %HostRequest{owner_ref: owner_ref, project_ref: project_ref}
    })

    refute_receive %Ash.Notifier.Notification{}, 300
  end
end
