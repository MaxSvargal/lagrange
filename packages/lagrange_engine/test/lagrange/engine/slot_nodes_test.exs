defmodule Lagrange.Engine.SlotNodesTest do
  @moduledoc """
  Two nodes booted with the release slots' distribution flags connect at boot,
  so a broadcast on one reaches a subscriber on the other: an ended session
  (`deployment/FR-071/S1`) and a run's progress (`deployment/FR-071/S2`). Their flags and ports come from the rendered
  files (`deployment/FR-086`).
  """
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @root Path.expand("../../../../..", __DIR__)
  @render Path.join(@root, "packages/lagrange_host/priv/bin/render.sh")
  @role Path.join(@root, "packages/lagrange_host/priv/ansible/roles/platform")
  @template Path.join(@role, "templates/slot.env.j2")
  @defaults "@" <> Path.join(@role, "defaults/main.yml")
  @table "@" <> Path.expand("../../fixtures/slots.yml", __DIR__)
  @pubsub Lagrange.Platform.PubSub

  describe "two booted slots" do
    setup %{tmp_dir: dir} do
      unique = System.unique_integer([:positive])
      names = %{"demo_a" => "slot_a_#{unique}", "demo_b" => "slot_b_#{unique}"}
      outgoing = boot("a", names, unique, render(dir, "a"))
      incoming = boot("b", names, unique, render(dir, "b"))

      assert :peer.call(incoming, Node, :list, [], :infinity) ==
               [:peer.call(outgoing, Node, :self, [], :infinity)]

      %{outgoing: outgoing, incoming: incoming}
    end

    @tag subject: ["deployment/FR-071/S1", "deployment/FR-086/S2"]
    test "ending sessions on the incoming slot disconnects a socket on the outgoing slot", ctx do
      topic = Lagrange.Accounts.socket_topic(Ecto.UUID.generate())
      assert relayed(ctx.outgoing, ctx.incoming, topic, :disconnect) == :disconnect
    end

    @tag subject: "deployment/FR-071/S2"
    test "progress recorded on the outgoing slot reaches a subscriber on the incoming slot",
         ctx do
      topic = Lagrange.Engine.Events.topic(Ecto.UUID.generate())
      event = {:stage_progress, %{step: "plan"}}
      assert relayed(ctx.incoming, ctx.outgoing, topic, event) == event
    end
  end

  @tag subject: ["LagrangeHost/slot-port-base-moves-own-ports", "deployment/FR-086/S1"]
  test "a slot's port base moves that slot's ports and no other file", %{tmp_dir: dir} do
    moved =
      ~s({"lagrange_default_slot_table": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4200, "dist_port": 4470}}})

    base = Path.join(dir, "base")
    shifted = Path.join(dir, "shifted")

    assert render(shifted, "b", [moved]) =~ "PORT=4200\nINTERNAL_PORT=4201\n"
    assert render(base, "b") =~ "PORT=4100\nINTERNAL_PORT=4101\n"
    assert render(shifted, "a", [moved]) == render(base, "a")
    assert render(base, "a") =~ "demo_b@127.0.0.1"
  end

  defp render(dir, slot, extra \\ []) do
    File.mkdir_p!(dir)
    dest = Path.join(dir, "slot-#{slot}.out")

    {out, status} =
      System.cmd(
        @render,
        [
          @template,
          dest,
          @defaults,
          @table,
          "lagrange_product=demo",
          "lagrange_slot=#{slot}" | extra
        ],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp boot(slot, names, unique, env_file) do
    flags =
      Enum.reduce(names, zflags(env_file), fn {from, to}, flags ->
        String.replace(flags, from, to)
      end)

    {:ok, peer, _node} =
      :peer.start(%{
        name: String.to_atom(names["demo_#{slot}"]),
        longnames: true,
        host: ~c"127.0.0.1",
        connection: :standard_io,
        args: [~c"-setcookie", ~c"slots#{unique}"],
        env: [{~c"ERL_ZFLAGS", String.to_charlist(flags)}]
      })

    :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()], :infinity)
    {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:phoenix_pubsub], :infinity)

    {_, _} =
      :peer.call(
        peer,
        Code,
        :eval_string,
        [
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
        ],
        :infinity
      )

    peer
  end

  defp zflags(env_file) do
    [_, flags] = Regex.run(~r/^ERL_ZFLAGS="(.*)"$/m, env_file)

    String.replace(flags, ~S(\"), ~S("))
  end

  defp relayed(subscriber, broadcaster, topic, message) do
    {_, _} =
      :peer.call(
        subscriber,
        Code,
        :eval_string,
        [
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
        ],
        :infinity
      )

    await_relayed(subscriber, broadcaster, topic, message)
  end

  # The broadcast is repeated until the subscriber holds it: the slots' pubsub
  # groups converge on their own time, and only the test's timeout bounds that.
  defp await_relayed(subscriber, broadcaster, topic, message) do
    :ok =
      :peer.call(broadcaster, Phoenix.PubSub, :broadcast, [@pubsub, topic, message], :infinity)

    case :peer.call(subscriber, :persistent_term, :get, [:relayed, :nothing_relayed], :infinity) do
      :nothing_relayed ->
        receive do
        after
          100 -> await_relayed(subscriber, broadcaster, topic, message)
        end

      relayed ->
        relayed
    end
  end
end
