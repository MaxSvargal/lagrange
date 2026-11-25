defmodule Lagrange.Loop.Store.Fence do
  @moduledoc """
  Fences a runner's writes by the epoch it took (`coding-loop/FR-301`). A
  runner holds `{loop, epoch}` for its process; a write of that process to
  its loop, its runs or its events checks, in the action's transaction,
  that no other loop or epoch holds a key of the loop's changes. A fenced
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
    case other(loop_id, epoch) do
      nil ->
        changeset

      lease ->
        Ash.Changeset.add_error(
          changeset,
          Ash.Error.Changes.InvalidChanges.exception(
            fields: [:epoch],
            message:
              "fenced: loop #{loop_id} writes at epoch #{epoch}, the key is at #{lease.epoch}",
            value: lease.epoch
          )
        )
    end
  end

  # The key of one of the loop's changes another loop or epoch holds, read
  # under a row lock in the write's transaction.
  defp other(loop_id, epoch) do
    case Ash.get(Loop, loop_id) do
      {:ok, loop} ->
        Lease
        |> Ash.Query.filter(repo_root == ^loop.repo_root and change in ^loop.changes)
        |> Ash.Query.lock("FOR UPDATE")
        |> Ash.read!()
        |> Enum.find(&(&1.loop_id != loop_id or &1.epoch != epoch))

      _ ->
        nil
    end
  end

  defp fenced(_changeset, {:error, error} = result, loop_id, epoch) do
    if fenced?(error, loop_id), do: record(loop_id, epoch)
    result
  end

  defp fenced?(%{errors: errors}, loop_id) when is_list(errors),
    do: Enum.any?(errors, &fenced?(&1, loop_id))

  defp fenced?(%{message: text}, loop_id) when is_binary(text),
    do: String.starts_with?(text, "fenced: loop #{loop_id}")

  defp fenced?(_error, _loop_id), do: false

  defp fenced(_changeset, result, _loop_id, _epoch), do: result

  defp record(loop_id, epoch) do
    {:ok, loop} = Ash.get(Loop, loop_id)
    lease = Lease |> Ash.Query.filter(repo_root == ^loop.repo_root and change in ^loop.changes)
    held = Ash.read!(lease) |> Enum.map(& &1.epoch) |> Enum.max(fn -> nil end)
    release()

    try do
      Ash.create!(
        Event,
        %{
          loop_id: loop_id,
          repo_root: loop.repo_root,
          change: List.first(loop.changes),
          kind: "fenced",
          data: %{"loop" => loop_id, "epoch" => epoch, "held" => held}
        },
        action: :record
      )
    after
      hold(loop_id, epoch)
    end
  end
end
