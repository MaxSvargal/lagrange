defmodule Lagrange.Resource.Verification.Require do
  @moduledoc """
  Runs one `requires` before its action's changes, through
  `Lagrange.Verification.Runtime.check/5` (`verification/FR-1247`). The
  check is `fun(input, record)`: the action's attributes and arguments, and
  the record before the write on update and destroy, else `nil`. A
  violation names the first caller outside the framework.
  """
  @moduledoc tier: :internal

  alias Lagrange.Verification.Runtime

  @framework [:ash, :spark, :splode, :reactor, :elixir, :stdlib, :kernel, :lagrange_resource]

  @doc "Checks `check` against `source`'s input and `record`."
  @spec verify(map(), {module(), atom()}, map(), struct() | nil) :: :ok | {:error, Exception.t()}
  def verify(source, check, input, record) do
    held? = Runtime.holds?(check, [input, record])

    Runtime.check(
      "#{inspect(source.resource)}.#{source.action.name}",
      :requires,
      Runtime.name(check, 2),
      held?,
      %{
        tenant_id: if(is_binary(source.tenant), do: source.tenant),
        caller: unless(held?, do: caller()),
        detail: %{"action" => to_string(source.action.name)},
        refusable: is_struct(source, Ash.Changeset)
      }
    )
  end

  defp caller do
    depth = :erlang.system_flag(:backtrace_depth, 64)
    {:current_stacktrace, frames} = Process.info(self(), :current_stacktrace)
    :erlang.system_flag(:backtrace_depth, depth)

    Enum.find_value(frames, fn {module, _fun, _arity, location} ->
      case :application.get_application(module) do
        {:ok, app} when app in @framework -> nil
        _outside -> if location[:line], do: "#{inspect(module)}:#{location[:line]}"
      end
    end)
  end
end

defmodule Lagrange.Resource.Verification.Require.Change do
  @moduledoc "A `requires` on create, update and destroy (`verification/FR-1247`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.Verification.Require

  @impl true
  def change(changeset, opts, _context) do
    record = if changeset.action.type in [:update, :destroy], do: changeset.data

    case Require.verify(
           changeset,
           opts[:check],
           Map.merge(changeset.attributes, changeset.arguments),
           record
         ) do
      :ok -> changeset
      {:error, error} -> Ash.Changeset.add_error(changeset, error)
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end

defmodule Lagrange.Resource.Verification.Require.Preparation do
  @moduledoc "A `requires` on read and generic actions (`verification/FR-1247`)."
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  alias Lagrange.Resource.Verification.Require

  @impl true
  def supports(_opts), do: [Ash.Query, Ash.ActionInput]

  @impl true
  def prepare(source, opts, _context) do
    :ok = Require.verify(source, opts[:check], source.arguments, nil)
    source
  end
end
