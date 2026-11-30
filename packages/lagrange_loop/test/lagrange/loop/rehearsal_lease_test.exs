# protects: coding-loop/FR-301 a running loop renews its key; with
# coding-loop/FR-378 a rehearsal's keys live only in the sandbox transaction,
# where no keeper runs, while a loop outside it still starts its keeper.
defmodule Lagrange.Loop.RehearsalLeaseTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "a renewal on another connection must find no key of the sandbox transaction"

  alias Lagrange.Loop.Lease.Keeper
  alias Lagrange.Loop.Rehearsal
  alias Lagrange.Loop.Store.{Lease, LoopMove}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  defp start!(root) do
    {:ok, loop} =
      LoopMove.start(%{
        repo_root: root,
        changes: ["c"],
        base: "main",
        kind: "code",
        owner: System.pid()
      })

    loop
  end

  defp leases(loop_id), do: Lease |> Ash.read!() |> Enum.filter(&(&1.loop_id == loop_id))

  # The renewal `Lease.renew/3` makes, run on a connection of its own, as the
  # keeper's pool connection runs it on the loop host: the keys it would renew.
  defp renewed_elsewhere(loop_id, epoch) do
    opts =
      Lagrange.Loop.Repo.config()
      |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir, :ssl])

    {:ok, conn} = Postgrex.start_link(opts)

    try do
      Postgrex.query!(
        conn,
        "UPDATE loop_leases SET expires_at = now() + interval '300 seconds' " <>
          "WHERE loop_id = $1 AND epoch = $2",
        [Ecto.UUID.dump!(loop_id), epoch]
      ).num_rows
    after
      GenServer.stop(conn)
    end
  end

  test "a loop inside the rehearsal sandbox starts no keeper its own connection would reap",
       %{dir: dir} do
    root = repo!(dir, @one)
    Process.flag(:trap_exit, true)

    {keeper, held, elsewhere} =
      Rehearsal.sandbox(fn ->
        a = start!(root)
        keeper = Keeper.start_link(a.id, 1, 300, renew_every: 50)
        Process.sleep(200)
        {keeper, leases(a.id), renewed_elsewhere(a.id, 1)}
      end)

    # The keys exist in the sandbox, and a renewal on any other connection
    # finds none of them: the condition under which the keeper exits.
    assert [%{change: "c", epoch: 1}] = held
    assert elsewhere == 0

    assert keeper == nil
    refute_received {:EXIT, _, {:reaped, _}}
  end

  test "a loop outside the rehearsal sandbox still starts its keeper", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root)

    keeper = Keeper.start_link(a.id, 1, 300, renew_every: 50)
    assert is_pid(keeper)

    Process.unlink(keeper)
    Process.exit(keeper, :kill)
  end
end
