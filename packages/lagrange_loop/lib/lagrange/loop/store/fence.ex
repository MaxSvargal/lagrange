defmodule Lagrange.Loop.Store.Fence do
  @moduledoc """
  Fences a runner's writes by the epoch it took (`coding-loop/FR-301`). A
  runner holds `{loop, epoch}` for its process; a write of that process to
  its loop, its runs or its events checks, in the action's transaction,
  that it still holds every key of its changes at that epoch. A fenced
  write changes nothing, fails the action naming both epochs, and records a
  `fenced` event once the transaction is gone.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Lease, Loop}

  @key :lagrange_loop_fence

  @doc "Holds `epoch` of `loop_id` for this process's writes."
  @spec hold(String.t(), pos_integer()) :: :ok
  def hold(loop_id, epoch) do
    Process.put(@key, {loop_id, epoch})
    :ok
  end

  @doc "Lets this process's writes go unfenced again."
  @spec release() :: :ok
  def release do
    Process.delete(@key)
    :ok
  end

  @impl true
  def change(changeset, _opts, _context) do
    with {loop_id, epoch} <- Process.get(@key),
         ^loop_id <- loop_of(changeset) do
      changeset
      |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
      |> Ash.Changeset.before_action(&check(&1, loop_id, epoch))
      |> Ash.Changeset.after_transaction(&fenced(&1, &2, loop_id, epoch))
    else
      _ -> changeset
    end
  end

  defp loop_of(%{resource: Loop, data: %{id: id}}), do: id

  defp loop_of(changeset),
    do: Ash.Changeset.get_attribute(changeset, :loop_id) || Map.get(changeset.data, :loop_id)

  defp check(changeset, loop_id, epoch) do
    case held(loop_id, epoch) do
      :ok ->
        changeset

      {:fenced, at} ->
        by = if at["holder"], do: ", held by loop #{at["holder"]}", else: ""

        Ash.Changeset.add_error(
          changeset,
          Ash.Error.Changes.InvalidChanges.exception(
            fields: [:epoch],
            message:
              "fenced: loop #{loop_id} writes at epoch #{epoch}, the key is at #{at["held"] || "none"}" <>
                by,
            value: at
          )
        )
    end
  end

  # Whether the loop still holds its keys at `epoch`, read under row locks in
  # the write's transaction, the loop's row first, as a finish takes them:
  # `{:fenced, at}` when another loop or epoch holds one of its changes or it
  # holds none (it was reaped), `at` naming the epoch and loop of such a key, or nil.
  defp held(loop_id, epoch) do
    case Loop
         |> Ash.Query.filter(id == ^loop_id)
         |> Ash.Query.lock("FOR UPDATE")
         |> Ash.read_one() do
      {:ok, %Loop{} = loop} ->
        leases =
          Lease
          |> Ash.Query.filter(repo_root == ^loop.repo_root and change in ^loop.changes)
          |> Ash.Query.lock("FOR UPDATE")
          |> Ash.read!()

        other = Enum.find(leases, &(&1.loop_id != loop_id or &1.epoch != epoch))

        cond do
          leases != [] and other == nil -> :ok
          other -> {:fenced, %{"held" => other.epoch, "holder" => other.loop_id}}
          true -> {:fenced, %{"held" => nil, "holder" => nil}}
        end

      _ ->
        :ok
    end
  end

  defp fenced(_changeset, {:error, error} = result, loop_id, epoch) do
    case fenced_at(error, loop_id) do
      {:fenced, held} -> record(loop_id, epoch, held)
      nil -> :ok
    end

    result
  end

  defp fenced(_changeset, result, _loop_id, _epoch), do: result

  # The epoch the check found, as its error carries it: the transaction that
  # read it is rolled back, so a read now may see the key as it was before.
  defp fenced_at(%{errors: errors}, loop_id) when is_list(errors),
    do: Enum.find_value(errors, &fenced_at(&1, loop_id))

  defp fenced_at(%{message: text} = error, loop_id) when is_binary(text) do
    if String.starts_with?(text, "fenced: loop #{loop_id}"), do: {:fenced, error.value}
  end

  defp fenced_at(_error, _loop_id), do: nil

  defp record(loop_id, epoch, held) do
    {:ok, loop} = Ash.get(Loop, loop_id)
    release()

    try do
      Ash.create!(
        Event,
        %{
          loop_id: loop_id,
          repo_root: loop.repo_root,
          change: List.first(loop.changes),
          kind: "fenced",
          data: Map.merge(%{"loop" => loop_id, "epoch" => epoch}, held)
        },
        action: :record
      )
    after
      hold(loop_id, epoch)
    end
  end
end
