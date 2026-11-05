defmodule Lagrange.Hosting.Workers.ReleaseSweep do
  @moduledoc """
  Releases the sandboxes of detached attachments (`sandbox/FR-251`): a
  sandbox the holder provisioned is released, one it found running is left,
  and a failing release backs off until `release_attempt_limit/0` attempts,
  then waits for an operator with its reason kept.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_reconcile, max_attempts: 1, unique: [period: 30]

  require Logger

  alias Lagrange.Hosting.Attachment
  alias Lagrange.Hosting.Sandboxes

  @release_attempt_limit 10
  @release_backoff_cap_minutes 60

  @spec release_attempt_limit() :: pos_integer()
  def release_attempt_limit, do: @release_attempt_limit

  @doc "When a release may be tried again after `attempts` failures, or `nil` after the last."
  @spec release_retry_at(pos_integer(), DateTime.t()) :: DateTime.t() | nil
  def release_retry_at(attempts, _now) when attempts >= @release_attempt_limit, do: nil
  def release_retry_at(1, now), do: now

  def release_retry_at(attempts, now) when attempts > 1 do
    minutes = min(Integer.pow(2, attempts - 2), @release_backoff_cap_minutes)
    DateTime.add(now, minutes * 60, :second)
  end

  @doc "The holders whose release is due now."
  @spec due_holder_refs() :: [Ecto.UUID.t()]
  def due_holder_refs, do: Enum.map(due(), & &1.holder_ref)

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    Enum.each(due(), &release/1)
  end

  defp due do
    Attachment
    |> Ash.Query.for_read(:due, %{}, authorize?: false)
    |> Ash.read!()
  end

  defp release(%Attachment{} = attachment) do
    case release_sandbox(attachment) do
      :ok -> update(attachment, :finish_release, %{})
      {:error, reason} -> note_failure(attachment, reason)
    end
  end

  defp release_sandbox(%Attachment{provisioned?: true, sandbox_ref: ref}) when is_binary(ref),
    do: Sandboxes.release(ref)

  defp release_sandbox(%Attachment{}), do: :ok

  defp note_failure(attachment, reason) do
    attempts = attachment.release_attempts + 1
    retry_at = release_retry_at(attempts, DateTime.utc_now())
    failure = reason |> describe() |> String.slice(0, 2_000)

    if is_nil(retry_at) do
      Logger.error(
        "hosting: attachment #{attachment.holder_ref} did not release after " <>
          "#{attempts} attempts; the sweep will not try again: #{failure}"
      )
    end

    update(attachment, :note_release_failure, %{
      release_attempts: attempts,
      release_retry_at: retry_at,
      release_failure: failure
    })
  end

  defp describe(reason) when is_binary(reason), do: reason
  defp describe(reason), do: inspect(reason, limit: 20)

  defp update(attachment, action, params) do
    case attachment
         |> Ash.Changeset.for_update(action, params, authorize?: false)
         |> Ash.update() do
      {:ok, _attachment} ->
        :ok

      {:error, error} ->
        Logger.warning(
          "hosting: attachment #{attachment.holder_ref}'s #{action} was not recorded: " <>
            inspect(error)
        )
    end
  end
end
