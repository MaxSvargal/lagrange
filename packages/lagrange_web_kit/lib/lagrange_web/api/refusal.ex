defimpl AshJsonApi.ToJsonApiError, for: Lagrange.Engine.Port.AgentRuns.Refused do
  def to_json_api_error(%{detail: reason} = error) do
    %AshJsonApi.Error{
      id: Ash.UUID.generate(),
      status_code: 422,
      code: LagrangeWeb.Api.Refusal.code(reason),
      title: "The run could not start",
      detail: Exception.message(error)
    }
  end
end

defmodule LagrangeWeb.Api.Refusal do
  @moduledoc """
  The machine-readable code for an engine refusal a client receives
  (`api/FR-006`): the refusal's tag, such as `thread_not_open`.
  """
  @moduledoc tier: :public

  @doc "The refusal's tag as a string."
  @spec code(term()) :: String.t()
  def code(reason) when is_atom(reason), do: Atom.to_string(reason)

  def code(reason) when is_tuple(reason) and is_atom(elem(reason, 0)),
    do: Atom.to_string(elem(reason, 0))

  def code(_reason), do: "refused"
end
