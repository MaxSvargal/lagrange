defmodule Lagrange.Loop.Store.LedgerRule do
  @moduledoc """
  The shape of a ledger entry (`coding-loop/FR-196`): a known kind, a state
  from its kind's set, a text of at most 280 characters, and a `decision`,
  `vitals` or `vitals_acted` entry (`coding-loop/FR-2039`) or `strategy`
  revision (`coding-loop/FR-2052`) or `strategy_pass` record
  (`coding-loop/FR-2057`), stateless and never edited.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @states %{
    "lane" => ["running", "handed_back", "landed", "parked"],
    "merge" => ["queued", "merging", "landed", "conflict"],
    "plan" => ["open", "done"],
    "directive" => ["open", "done"],
    "delegate" => ["open", "done"],
    "decision" => [],
    "vitals" => [],
    "vitals_acted" => [],
    "strategy" => [],
    "strategy_pass" => []
  }
  @fixed for {kind, []} <- @states, do: kind
  @limit 280

  @doc "The states of each kind, the first one a new entry's default."
  @spec states() :: %{String.t() => [String.t()]}
  def states, do: @states

  @impl true
  def validate(changeset, _opts, _context) do
    kind = Ash.Changeset.get_attribute(changeset, :kind)
    state = Ash.Changeset.get_attribute(changeset, :state)
    text = Ash.Changeset.get_attribute(changeset, :text) || ""

    cond do
      changeset.action_type == :update and changeset.data.kind in @fixed ->
        {:error,
         field: :kind,
         message:
           "#{changeset.data.kind} #{changeset.data.key} is unchangeable: write a new #{changeset.data.kind} instead"}

      not Map.has_key?(@states, kind) ->
        {:error,
         field: :kind,
         message:
           "kind #{inspect(kind)} is not a ledger kind; the kinds are #{Enum.join(Map.keys(@states), ", ")}"}

      kind in @fixed and state != nil ->
        {:error, field: :state, message: "a #{kind} has no state, got #{inspect(state)}"}

      kind not in @fixed and state not in @states[kind] ->
        {:error,
         field: :state,
         message:
           "state #{inspect(state)} is not a state of #{kind}; its states are #{Enum.join(@states[kind], ", ")}"}

      String.length(text) > @limit ->
        {:error,
         field: :text,
         message:
           "text is #{String.length(text)} characters, over the limit of #{@limit}: an entry points at the repository, it does not copy it"}

      true ->
        :ok
    end
  end
end
