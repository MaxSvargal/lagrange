defmodule Lagrange.Platform.Test.SettleLockedTest do
  @moduledoc "`Lagrange.Platform.Test.settle/1` leaves a committed job another test holds (`testing/FR-076`)."
  # Sync: shared_sandbox -- commits an Oban job every sandboxed test would see.
  use Lagrange.Platform.DataCase, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Platform.Test.SettleTest.Hop

  setup do
    held =
      Sandbox.unboxed_run(Repo, fn -> Oban.insert!(Hop.new(%{"hops" => 0, "reply" => ""})) end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn -> Repo.delete_all(where(Oban.Job, id: ^held.id)) end)
    end)

    test = self()

    holder =
      spawn_link(fn ->
        :ok = Sandbox.checkout(Repo)
        Repo.query!("SELECT id FROM oban_jobs WHERE id = $1 FOR UPDATE", [held.id])
        send(test, :held)

        receive do
          :release -> :ok
        end
      end)

    assert_receive :held
    on_exit(fn -> send(holder, :release) end)
    %{held: held}
  end

  @tag subject: "Lagrange.Platform.Test.settle/held-job-left"
  test "a job another transaction holds is neither run nor named past the deadline", %{
    held: held
  } do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    {:ok, _} = Oban.insert(Hop.new(%{"reply" => reply, "hops" => 0}))

    assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 0)
    assert_received :settled
    assert Repo.reload!(held).state == "available"
  end
end
