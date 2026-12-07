defmodule Lagrange.Platform.Test.CommittedJob do
  @moduledoc "Commits a job outside the test's transaction, as another test or process would, and deletes it `on_exit`."

  alias Ecto.Adapters.SQL.Sandbox

  @doc "Commits an available job of `worker` on `queue` with `meta` and `args`; returns its id."
  @spec commit(module(), atom(), map(), map()) :: pos_integer()
  def commit(worker, queue, meta, args) do
    repo = Lagrange.Platform.Config.repo()
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {1, [%{id: id}]} =
      Sandbox.unboxed_run(repo, fn ->
        repo.insert_all(
          "oban_jobs",
          [
            %{
              state: "available",
              queue: Atom.to_string(queue),
              worker: inspect(worker),
              args: args,
              priority: 0,
              inserted_at: now,
              scheduled_at: now,
              errors: [],
              tags: [],
              meta: meta
            }
          ],
          returning: [:id]
        )
      end)

    ExUnit.Callbacks.on_exit(fn ->
      Sandbox.unboxed_run(repo, fn -> repo.query!("DELETE FROM oban_jobs WHERE id = $1", [id]) end)
    end)

    id
  end
end
