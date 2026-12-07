defmodule Lagrange.Loop.Attended do
  @moduledoc """
  Whether the person is at the loop (`coding-loop/FR-2040`): derived from
  their last act, never stored. No act of the person for one vitals window
  is `:unattended`; any act ends it at once.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @doc """
  `:attended` or `:unattended` for `root` at `:now`, the window being
  `:minutes` (default 60, the `loop: [vitals: [minutes:]]` clock).
  """
  @spec state(Path.t(), keyword()) :: :attended | :unattended
  def state(root, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    minutes = opts[:minutes] || 60

    case last_act(root, now) do
      nil -> :unattended
      at -> if DateTime.diff(now, at) < minutes * 60, do: :attended, else: :unattended
    end
  end

  @doc "The brief's line for `state/2`."
  @spec line(:attended | :unattended) :: String.t()
  def line(:attended), do: "attended: true"
  def line(:unattended), do: "attended: false"

  defp last_act(root, now) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "act" and inserted_at <= ^now)
    |> Ash.Query.filter(is_nil(data[:actor]) or data[:actor] == "person")
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [event] -> event.inserted_at
      [] -> nil
    end
  end
end
