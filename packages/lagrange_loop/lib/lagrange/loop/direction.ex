defmodule Lagrange.Loop.Direction do
  @moduledoc """
  A strategic task from an operator or the operator's tool to the
  orchestrator (`coding-loop/FR-2045`): an inbox item of kind `direction`,
  keyed `direction:N`, holding the decision, its reason, the done criterion,
  the evidence to return and the metric it expects to move. The
  orchestrator closes it with the evidence and the records it read, or
  refuses it with a reason; each records a `direction_closed` event. The
  operator's revert records `direction_reverted`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Item}

  @fields ~w(decision reason done evidence metric)a

  @doc """
  Opens direction N+1 from `attrs`: `:decision`, `:reason`, `:done`,
  `:evidence` and `:metric` required, `:predict` (`"OP VALUE"`), `:act`,
  `:tool` and `:operator` optional; refused when one required field is
  missing.
  """
  @spec open(Path.t(), map()) :: {:ok, struct()} | {:error, String.t()}
  def open(root, attrs) do
    case Enum.filter(@fields, &(attrs[&1] in [nil, ""])) do
      [] ->
        id = to_string(length(all(root)) + 1)

        data =
          %{
            "id" => id,
            "decision" => attrs.decision,
            "done" => attrs.done,
            "evidence" => attrs.evidence,
            "metric" => attrs.metric,
            "act" => attrs[:act],
            "tool" => attrs[:tool],
            "operator" => attrs[:operator]
          }
          |> Map.merge(predict(attrs[:predict]))

        {:ok,
         Inbox.open(root, %{
           kind: "direction",
           addressee: "orchestrator",
           key: "direction:" <> id,
           reason: "direction #{id}: #{attrs.decision}; #{attrs.reason}; done when #{attrs.done}",
           data: data
         })}

      missing ->
        {:error, "give " <> Enum.map_join(missing, ", ", &"--#{&1}")}
    end
  end

  defp predict(nil), do: %{}

  defp predict(text) do
    case String.split(text, " ", parts: 2, trim: true) do
      [op, value] -> %{"op" => op, "value" => value}
      _ -> %{"op" => nil, "value" => text}
    end
  end

  @doc "Closes the open direction `id` with the evidence and the records it read."
  @spec close(Path.t(), String.t(), String.t() | nil, String.t() | nil) ::
          {:ok, struct()} | {:error, String.t()}
  def close(_root, _id, evidence, read) when evidence in [nil, ""] or read in [nil, ""],
    do: {:error, "close needs --evidence TEXT and --read REFS"}

  def close(root, id, evidence, read) do
    refs = read |> String.split(",", trim: true) |> Enum.map(&String.trim/1)
    finish(root, id, %{"outcome" => "closed", "evidence" => evidence, "read" => refs})
  end

  @doc "Refuses the open direction `id` with `reason`."
  @spec refuse(Path.t(), String.t(), String.t() | nil) :: {:ok, struct()} | {:error, String.t()}
  def refuse(_root, _id, reason) when reason in [nil, ""],
    do: {:error, "refuse needs --reason TEXT"}

  def refuse(root, id, reason),
    do: finish(root, id, %{"outcome" => "refused", "reason" => reason})

  @doc "Records the operator's revert of direction `id`, open or closed."
  @spec revert(Path.t(), String.t(), String.t() | nil) :: {:ok, struct()} | {:error, String.t()}
  def revert(root, id, operator) do
    case Enum.find(all(root), &(&1.key == "direction:" <> id)) do
      nil -> {:error, "no direction #{id}"}
      item -> {:ok, event(root, "direction_reverted", item, %{"operator" => operator})}
    end
  end

  @doc "Every direction of `root`, oldest first; `:open` keeps the open ones, `:operator` one operator's."
  @spec list(Path.t(), keyword()) :: [struct()]
  def list(root, opts \\ []) do
    for item <- all(root),
        !opts[:open] or is_nil(item.closed_at),
        is_nil(opts[:operator]) or item.data["operator"] == opts[:operator],
        do: item
  end

  @doc "A direction's line for `direction list`."
  @spec line(struct()) :: String.t()
  def line(item) do
    state = if item.closed_at, do: "closed", else: "open"
    by = Enum.reject([item.data["operator"], item.data["tool"]], &is_nil/1)
    by = if by == [], do: "", else: " (#{Enum.join(by, " by ")})"
    "#{item.key} #{state}#{by}: #{item.reason}"
  end

  defp finish(root, id, data) do
    case Enum.find(Inbox.rows(root), &(&1.kind == "direction" and &1.key == "direction:" <> id)) do
      nil ->
        {:error, "no open direction #{id}"}

      item ->
        Ash.update!(item, %{}, action: :close)
        {:ok, event(root, "direction_closed", item, data)}
    end
  end

  defp event(root, kind, item, data) do
    Ash.create!(
      Event,
      %{repo_root: root, kind: kind, data: Map.merge(%{"key" => item.key}, data)},
      action: :record
    )
  end

  defp all(root) do
    Item
    |> Ash.Query.filter(repo_root == ^root and kind == "direction")
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
  end
end
