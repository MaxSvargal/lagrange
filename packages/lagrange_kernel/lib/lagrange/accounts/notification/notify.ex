defmodule Lagrange.Accounts.Notification.Notify do
  @moduledoc """
  The effect a product declares to notify of an action (`accounts/FR-091`):
  recorded in the action's transaction by the outbox, it runs
  `Lagrange.Accounts.Notification.notify/5` after commit, so a rolled-back
  action notifies nobody (`platform/FR-021`).

      effects do
        effect :notify_failed,
          on: [:fail],
          run: Lagrange.Accounts.Notification.Notify,
          payload: &%{subject: :report_failed, subject_ref: &1.id, name: &1.name}
      end

  The payload names the declared `subject` and the `subject_ref` it is about;
  every other key is a fact the sender's `render/2` receives, keyed by the
  atom it was written with. A subject the release does not know fails the
  run, so the outbox shows it.
  """
  @moduledoc tier: :extension
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Accounts.Notification

  @impl true
  def run(payload, context) do
    {subject, payload} = Map.pop(payload, "subject")
    {subject_ref, facts} = Map.pop(payload, "subject_ref")

    case subject(subject) do
      {:ok, subject} ->
        Notification.notify(context.tenant_id, subject, ref(subject_ref), Map.new(facts, &fact/1))

      :error ->
        {:error, {:unknown_subject, subject}}
    end
  end

  defp subject(subject) when is_atom(subject) and not is_nil(subject), do: {:ok, subject}

  defp subject(subject) when is_binary(subject) do
    {:ok, String.to_existing_atom(subject)}
  rescue
    ArgumentError -> :error
  end

  defp subject(_subject), do: :error

  defp ref(nil), do: nil
  defp ref(subject_ref), do: to_string(subject_ref)

  # The payload's keys come back as strings; each was written as an atom,
  # so the atom exists. A key that is no atom stays a string.
  defp fact({key, value}) when is_binary(key) do
    {String.to_existing_atom(key), value}
  rescue
    ArgumentError -> {key, value}
  end

  defp fact(pair), do: pair
end
