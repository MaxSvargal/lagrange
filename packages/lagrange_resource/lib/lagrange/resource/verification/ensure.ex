defmodule Lagrange.Resource.Verification.Ensure do
  @moduledoc """
  Runs one `ensures` after its action succeeds, through
  `Lagrange.Verification.Runtime.check/5` (`verification/FR-004`,
  `verification/FR-005`). The action's result is returned unchanged; on
  create, update and destroy a recorded violation is written after the
  transaction, so a rolled-back action keeps it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Verification.Runtime

  @doc "Checks `check` against `result` and the changeset, query or input it came from."
  @spec verify(map(), {module(), atom()}, term(), (map() -> any()) | nil) ::
          :ok | {:error, Exception.t()}
  def verify(source, check, result, defer \\ nil) do
    Runtime.check(
      "#{inspect(source.resource)}.#{source.action.name}",
      :ensures,
      Runtime.name(check, 2),
      Runtime.holds?(check, [result, source]),
      %{
        tenant_id: tenant_id(source),
        detail: %{"action" => to_string(source.action.name)},
        defer: defer,
        refusable: is_struct(source, Ash.Changeset)
      }
    )
  end

  defp tenant_id(source) do
    case source.context do
      %{tenant_id: id} when is_binary(id) -> id
      %{private: %{tenant_id: id}} when is_binary(id) -> id
      _ -> if is_binary(source.tenant), do: source.tenant
    end
  end
end

defmodule Lagrange.Resource.Verification.Ensure.Change do
  @moduledoc "An `ensures` on create, update and destroy (`verification/FR-004`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.Verification.Ensure
  alias Lagrange.Verification.Runtime

  @impl true
  def change(changeset, opts, _context) do
    key = {__MODULE__, make_ref()}
    defer = &Process.put(key, [&1 | Process.get(key, [])])

    changeset
    |> Ash.Changeset.after_action(fn changeset, result ->
      with :ok <- Ensure.verify(changeset, opts[:check], result, defer), do: {:ok, result}
    end)
    |> Ash.Changeset.after_transaction(fn _changeset, result ->
      key |> Process.delete() |> List.wrap() |> Enum.reverse() |> Enum.each(&Runtime.record/1)
      result
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end

defmodule Lagrange.Resource.Verification.Ensure.Preparation do
  @moduledoc "An `ensures` on read and generic actions (`verification/FR-004`)."
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  alias Lagrange.Resource.Verification.Ensure

  @impl true
  def supports(_opts), do: [Ash.Query, Ash.ActionInput]

  @impl true
  def prepare(%Ash.Query{} = query, opts, _context) do
    Ash.Query.after_action(query, fn query, results ->
      Ensure.verify(query, opts[:check], results)
      {:ok, results}
    end)
  end

  def prepare(%Ash.ActionInput{} = input, opts, _context) do
    Ash.ActionInput.after_action(input, fn input, result ->
      Ensure.verify(input, opts[:check], result)
      {:ok, result}
    end)
  end
end
