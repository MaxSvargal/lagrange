defmodule Lagrange.ModelAccess.Images.BatchTopicTest do
  @moduledoc "An image batch's results are broadcast under its tenant (`engine/FR-618`)."
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Images

  @tag scenario: "engine/FR-618/S4"
  test "a batch's slots reach its tenant's subscriber and not another tenant's on the project" do
    tenant_id = Ash.UUID.generate()
    other_id = Ash.UUID.generate()
    project_id = Ash.UUID.generate()
    pubsub = Lagrange.ModelAccess.Config.pubsub()

    Phoenix.PubSub.subscribe(pubsub, Images.topic(tenant_id, project_id))

    test = self()

    stranger =
      Task.async(fn ->
        Phoenix.PubSub.subscribe(pubsub, Images.topic(other_id, project_id))
        send(test, :stranger_subscribed)

        receive do
          {:image_generated, _, _, _} = message -> message
        after
          1_000 -> nil
        end
      end)

    assert_receive :stranger_subscribed
    {:ok, batch} = Images.batch("a lighthouse", 1, tenant_id: tenant_id, project_id: project_id)

    assert_receive {:image_generated, batch_id, 0, _outcome}, 5_000
    assert batch_id == batch.id
    assert Task.await(stranger) == nil
  end
end
