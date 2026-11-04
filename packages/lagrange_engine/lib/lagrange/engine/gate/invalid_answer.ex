defmodule Lagrange.Engine.Gate.InvalidAnswer do
  @moduledoc """
  A gate's answer refused field by field (`engine/FR-454`): `errors` is a
  keyword list of field to message, in declared order.
  """
  @moduledoc tier: :public
  defexception [:gate_id, :action, errors: []]

  @type t :: %__MODULE__{gate_id: String.t() | nil, action: atom() | nil, errors: keyword()}

  @impl true
  def message(%__MODULE__{gate_id: gate_id, action: action, errors: errors}) do
    fields = Enum.map_join(errors, "; ", fn {field, message} -> "#{field} #{message}" end)
    "gate #{gate_id} refused #{inspect(action)}: #{fields}"
  end
end
