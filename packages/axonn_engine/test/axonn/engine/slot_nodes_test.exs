defmodule Axonn.Engine.SlotNodesTest do
  @moduledoc """
  Two nodes booted with the release slots' distribution flags connect at boot,
  so a broadcast on one reaches a subscriber on the other: an ended session
  (`deployment/FR-071/S1`) and a run's progress (`deployment/FR-071/S2`).
  """
  use ExUnit.Case, async: true

  @slots Path.expand("../../../../../packages/axonn_host/priv/ansible/roles/platform/files", __DIR__)
  @pubsub Axonn.Platform.PubSub

  setup do
    unique = System.unique_integer([:positive])
    names = %{"axonn_a" => "slot_a_#{unique}", "axonn_b" => "slot_b_#{unique}"}
    outgoing = boot("a", names, unique)
    incoming = boot("b", names, unique)
    assert :peer.call(incoming, Node, :list, []) == [:peer.call(outgoing, Node, :self, [])]
    %{outgoing: outgoing, incoming: incoming}
  end

  @tag subject: "deployment/FR-071/S1"
  test "ending sessions on the incoming slot disconnects a socket on the outgoing slot", ctx do
    topic = Axonn.Accounts.socket_topic(Ecto.UUID.generate())
    assert relayed(ctx.outgoing, ctx.incoming, topic, :disconnect) == :disconnect
  end

  @tag subject: "deployment/FR-071/S2"
  test "progress recorded on the outgoing slot reaches a page on the incoming slot", ctx do
    topic = Axonn.Engine.Events.topic(Ecto.UUID.generate())
    event = {:stage_progress, %{step: "plan"}}
    assert relayed(ctx.incoming, ctx.outgoing, topic, event) == event
  end

  defp boot(slot, names, unique) do
    flags =
      Enum.reduce(names, zflags(slot), fn {from, to}, flags -> String.replace(flags, from, to) end)

    {:ok, peer, _node} =
      :peer.start(%{
        name: String.to_atom(names["axonn_#{slot}"]),
        longnames: true,
        host: ~c"127.0.0.1",
        connection: :standard_io,
        args: [~c"-setcookie", ~c"slots#{unique}"],
        env: [{~c"ERL_ZFLAGS", String.to_charlist(flags)}]
      })

    :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()])
    {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:phoenix_pubsub])

    {_, _} =
      :peer.call(peer, Code, :eval_string, [
        """
        parent = self()
        spawn(fn ->
          {:ok, _} = Phoenix.PubSub.Supervisor.start_link(name: pubsub)
          send(parent, :started)
          receive do: (:never -> :ok)
        end)
        receive do: (:started -> :ok)
        """,
        [pubsub: @pubsub]
      ])

    peer
  end

  defp zflags(slot) do
    [_, flags] =
      Regex.run(~r/^ERL_ZFLAGS="(.*)"$/m, File.read!(Path.join(@slots, "slot-#{slot}.env")))

    String.replace(flags, ~S(\"), ~S("))
  end

  defp relayed(subscriber, broadcaster, topic, message) do
    {_, _} =
      :peer.call(subscriber, Code, :eval_string, [
        """
        parent = self()
        pid = spawn(fn ->
          :ok = Phoenix.PubSub.subscribe(pubsub, topic)
          send(parent, :subscribed)
          receive do: (message -> :persistent_term.put(:relayed, message))
        end)
        receive do: (:subscribed -> :ok)
        """,
        [pubsub: @pubsub, topic: topic]
      ])

    await_relayed(subscriber, broadcaster, topic, message, 50)
  end

  defp await_relayed(_subscriber, _broadcaster, _topic, _message, 0), do: :nothing_relayed

  defp await_relayed(subscriber, broadcaster, topic, message, tries) do
    :ok = :peer.call(broadcaster, Phoenix.PubSub, :broadcast, [@pubsub, topic, message])

    case :peer.call(subscriber, :persistent_term, :get, [:relayed, :nothing_relayed]) do
      :nothing_relayed ->
        receive do
        after
          100 -> await_relayed(subscriber, broadcaster, topic, message, tries - 1)
        end

      relayed ->
        relayed
    end
  end
end
