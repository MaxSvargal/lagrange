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

  # The derived kit's way to see what an action would have left (`testing/FR-1050`).
  @doc false
  @spec only([atom()], (-> result)) :: result when result: term()
  def only(names, fun) do
    Process.put(@only, names)
    fun.()
  after
    Process.delete(@only)
  end

  @strict {__MODULE__, :strict}

  # The contract property holds every invariant, whatever it enforces (`verification/FR-1248`):
  # a broken row raises, which rolls the action back, unless the tenant switched the check off.
  @doc false
  @spec strict((-> result)) :: result when result: term()
  def strict(fun) do
    Process.put(@strict, true)
    fun.()
  after
    Process.delete(@strict)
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

  defp enforced({:ok, [_ | _]} = broken, enforcement, invariant) do
    cond do
      Process.get(@strict) ->
        raise Lagrange.Verification.Violated,
          subject: inspect(invariant.resource),
          check: :invariant,
          function: Atom.to_string(invariant.name)

      enforcement == :refuse ->
        {:error, refusal(invariant)}

      true ->
        broken
    end
  end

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
