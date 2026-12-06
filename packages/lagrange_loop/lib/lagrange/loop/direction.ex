defmodule Lagrange.Loop.Direction do
  @moduledoc """
  A strategic task from an operator or the operator's tool to the
  orchestrator (`coding-loop/FR-2053`): an inbox item of kind `direction`,
  keyed `direction:N`, holding the decision, its reason, the done criterion,
  the evidence to return and the metric it expects to move. The
  orchestrator closes it with the evidence and the records it read, or
  refuses it with a reason; each records a `direction_closed` event. The
  operator's revert records `direction_reverted`. An act no standing grant
  covers is refused and put to the person (`coding-loop/FR-2051`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.{Deny, Policy, Repository}
  alias Lagrange.Loop.Store.{Event, Item}

  @fields ~w(decision reason done evidence metric)a
  @actions ~w(answer close rerun land converge deploy approve)a

  @doc """
  Opens direction N+1 from `attrs`: `:decision`, `:reason`, `:done`,
  `:evidence` and `:metric` required, `:predict` (`"OP VALUE"`), `:act`,
  `:source`, `:tool` and `:operator` optional; refused when one required field is
  missing. A direction with `:act` the grants do not cover (`admit/3`)
  is refused at once with reason `no grant`; `opts[:policy]` names the
  policy file.
  """
  @spec open(Path.t(), map(), keyword()) ::
          {:ok, struct()} | {:refused, struct()} | {:error, String.t()}
  def open(root, attrs, opts \\ []) do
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
            "operator" => attrs[:operator],
            "source" => attrs[:source]
          }
          |> Map.merge(predict(attrs[:predict]))

        item =
          Inbox.open(root, %{
            kind: "direction",
            addressee: "orchestrator",
            key: "direction:" <> id,
            reason:
              "direction #{id}: #{attrs.decision}; #{attrs.reason}; done when #{attrs.done}",
            data: data
          })

        admitted(root, item, opts)

      missing ->
        {:error, "give " <> Enum.map_join(missing, ", ", &"--#{&1}")}
    end
  end

  @doc """
  Whether the direction `item`'s act (`VERB:TARGET`) may run: admitted with
  no act, refused with what `Steward.Deny` names, and otherwise admitted
  only when an entry of the policy at `Steward.Policy.path(opts)` allows
  the verb for this repository on the act's target. A policy that cannot
  be read grants nothing.
  """
  @spec admit(Path.t(), struct(), keyword()) :: :admitted | {:refused, String.t()}
  def admit(root, item, opts \\ []) do
    case item.data["act"] do
      act when act in [nil, ""] ->
        :admitted

      act ->
        [verb | target] = String.split(act, ":", parts: 2)
        action = Enum.find(@actions, &(Atom.to_string(&1) == verb))
        trigger = %{"id" => item.key, "row" => "direction", "target" => List.first(target)}

        cond do
          is_nil(action) -> {:refused, "#{verb} is no grantable action"}
          denied = Deny.denied(action, trigger, root) -> {:refused, elem(denied, 1)}
          granted?(root, action, trigger, opts) -> :admitted
          true -> {:refused, "no policy entry allows #{act}"}
        end
    end
  end

  defp granted?(root, action, trigger, opts) do
    case Policy.read(Policy.path(opts)) do
      {:ok, policy} ->
        policy
        |> Policy.matching(Repository.name(root), trigger)
        |> Enum.any?(&(&1.action == action))

      {:error, _} ->
        false
    end
  end

  defp admitted(root, item, opts) do
    case admit(root, item, opts) do
      :admitted ->
        {:ok, item}

      {:refused, why} ->
        {:ok, _} =
          finish(root, item.data["id"], %{"outcome" => "refused", "reason" => "no grant"})

        by = item.data["tool"] || item.data["operator"]

        Inbox.open(root, %{
          kind: "direction_ungranted",
          addressee: "person",
          key: "direction_ungranted:" <> item.data["id"],
          reason:
            "#{by} recommends for #{item.data["operator"]}: #{item.reason}; no grant covers #{item.data["act"]}",
          data: %{
            "direction" => item.key,
            "act" => item.data["act"],
            "tool" => item.data["tool"],
            "operator" => item.data["operator"],
            "why" => why
          }
        })

        {:refused, item}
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
