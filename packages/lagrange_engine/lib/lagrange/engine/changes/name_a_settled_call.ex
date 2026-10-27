defmodule Lagrange.Engine.Changes.NameASettledCall do
  @moduledoc """
  Gives a `:tool_call` settle that arrived without a `name` the name its own
  invoke carried.

  `Lagrange.Engine.RunEvent.Validations.TranscriptPayload` refuses a row without a
  name, but a settle is the second half of a row whose invoke already said it:
  refusing it loses the call's result over a defect the platform can repair. So the
  name comes from the invoke sharing the settle's `tool_use_id` in the same run, or
  a placeholder when none said one; either way the defect is logged for the emitter.

  ⚠️ Only a SETTLE with a missing or empty name. An invoke without one, or a settle
  with no `tool_use_id`, is still refused. Runs before the validation.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  @placeholder "unknown"

  @invoked_name """
  SELECT payload->>'name'
    FROM engine_run_events
   WHERE run_id = $1
     AND kind = 'tool_call'
     AND payload->>'tool_use_id' = $2
     AND coalesce(payload->>'name', '') <> ''
   ORDER BY seq
   LIMIT 1
  """

  @doc "The name a settle takes when no invoke of its call said one."
  @spec placeholder() :: String.t()
  def placeholder, do: @placeholder

  @impl true
  def change(changeset, _opts, _context) do
    payload = Ash.Changeset.get_attribute(changeset, :payload)

    with :tool_call <- Ash.Changeset.get_attribute(changeset, :kind),
         true <- is_map(payload),
         id when is_binary(id) and id != "" <- fetch(payload, "tool_use_id", :tool_use_id),
         status when is_binary(status) and status != "invoked" <-
           fetch(payload, "status", :status),
         true <- fetch(payload, "name", :name) in [nil, ""] do
      run_id = Ash.Changeset.get_attribute(changeset, :run_id)
      name = invoked_name(run_id, id)

      Logger.warning(
        "agents: a :tool_call settle for #{inspect(id)} on run #{run_id} " <>
          "carried no `name` (028 FR-026); drawn as #{inspect(name)}. " <>
          "The emitter should send the invoke's name with its settle."
      )

      # In the key form the payload already uses, so it stays one form.
      key = if Map.has_key?(payload, "tool_use_id"), do: "name", else: :name
      payload = payload |> Map.drop(["name", :name]) |> Map.put(key, name)

      Ash.Changeset.force_change_attribute(changeset, :payload, payload)
    else
      _not_a_nameless_settle -> changeset
    end
  end

  defp invoked_name(run_id, id) do
    with {:ok, run} <- Ecto.UUID.dump(to_string(run_id)),
         %{rows: [[name]]} when is_binary(name) <-
           Lagrange.Resource.repo().query!(@invoked_name, [run, id]) do
      name
    else
      _no_invoke -> @placeholder
    end
  end

  defp fetch(payload, key, atom) do
    case Map.fetch(payload, key) do
      {:ok, value} -> value
      :error -> Map.get(payload, atom)
    end
  end
end
