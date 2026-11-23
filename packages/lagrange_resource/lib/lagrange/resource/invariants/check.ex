defmodule Lagrange.Resource.Invariants.Check do
  @moduledoc """
  Checks the invariants an action can break, after it and before its
  transaction commits (`platform/FR-127`), and reports after the transaction
  (`platform/FR-128`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.Invariants.{Info, Invariant, Issue, Rows, Sink}

  @impl true
  def change(changeset, _opts, context) do
    key = {__MODULE__, make_ref()}

    changeset
    |> Ash.Changeset.after_action(fn changeset, result ->
      changeset.resource
      |> Info.invariants()
      |> Enum.filter(&(changeset.action.name in &1.after and checked?(&1.name)))
      |> Enum.reduce_while({:ok, result}, fn invariant, ok ->
        case check(invariant, changeset, result) do
          {:ok, broken} ->
            issues = Enum.map(broken, &issue(invariant, &1, changeset, context.actor))
            Process.put(key, Process.get(key, []) ++ issues)
            {:cont, ok}

          {:error, error} ->
            {:halt, {:error, error}}
        end
      end)
    end)
    |> Ash.Changeset.after_transaction(fn _changeset, result ->
      issues = key |> Process.delete() |> List.wrap()
      if match?({:ok, _}, result), do: Enum.each(issues, &Sink.hand/1)
      result
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  @only {__MODULE__, :only}

  @doc """
  Runs `fun` with the calling process checking only the invariants `names`
  lists: the derived kit's way to see what an action would have left
  (`testing/FR-1050`).
  """
  @spec only([atom()], (-> result)) :: result when result: term()
  def only(names, fun) do
    Process.put(@only, names)
    fun.()
  after
    Process.delete(@only)
  end

  defp checked?(name) do
    case Process.get(@only) do
      nil -> true
      names -> name in names
    end
  end

  @doc "The broken rows to report, or the refusal."
  @spec check(Invariant.t(), Ash.Changeset.t(), Ash.Resource.record()) ::
          {:ok, [Rows.broken()]} | {:error, term()}
  def check(invariant, changeset, result) do
    tenant = tenant(changeset)

    case Invariant.enforcement(invariant, tenant) do
      :off ->
        {:ok, []}

      enforcement ->
        invariant
        |> Rows.broken(tenant, Rows.touched(invariant, result, changeset))
        |> enforced(enforcement, invariant)
    end
  end

  defp enforced({:ok, [_ | _]}, :refuse, invariant), do: {:error, refusal(invariant)}
  defp enforced(broken, _enforcement, _invariant), do: broken

  defp refusal(invariant) do
    Ash.Error.Invalid.exception(
      errors: [Ash.Error.Changes.InvalidChanges.exception(message: invariant.explain)]
    )
  end

  defp issue(invariant, row, changeset, actor) do
    %{
      Issue.new(invariant, row, tenant(changeset))
      | action: changeset.action.name,
        actor: actor
    }
  end

  defp tenant(changeset),
    do: changeset.to_tenant || changeset.tenant || changeset.context[:tenant_id]
end
