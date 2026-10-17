defmodule Axonn.Engine.Routes.Check do
  @moduledoc """
  The compile-time checks on a route table (`agents/FR-282`): every route
  starts at a step of the pipeline that declares it, only `template_edit` and
  `design_copy` start at none, and a route declares nothing but `start`.
  """

  @parked [:template_edit, :design_copy]

  @doc """
  Returns `routes`, each a name with a map of settings, when the table is
  sound against the default pipeline; raises `ArgumentError` naming the fault.
  """
  @spec check!(map()) :: map()
  def check!(routes) when is_map(routes) do
    Enum.each(routes, fn {name, route} -> check_route!(name, route) end)
    routes
  end

  @doc """
  Returns a pipeline's `routes`, each a name with its start, when every start
  is one of `stages`; raises `ArgumentError` naming the fault.
  """
  @spec check!(%{atom() => term()}, [Axonn.Engine.Pipeline.Stage.t()]) :: %{atom() => term()}
  def check!(routes, stages) when is_map(routes) do
    Enum.each(routes, fn {name, start} -> check_start!(name, {:ok, start}, stages) end)
    routes
  end

  defp check_route!(name, route) when is_atom(name) and is_map(route) do
    case Map.keys(route) -- [:start] do
      [] ->
        :ok

      extra ->
        raise ArgumentError, "route #{name} declares #{inspect(extra)}; a route has only start:"
    end

    check_start!(name, Map.fetch(route, :start), Axonn.Engine.Pipeline.stages())
  end

  defp check_route!(name, _route),
    do: raise(ArgumentError, "route #{inspect(name)} is not a name with a map of settings")

  defp check_start!(name, {:ok, nil}, _stages) when name in @parked, do: :ok

  defp check_start!(name, {:ok, nil}, _stages),
    do: raise(ArgumentError, "route #{name} starts at no stage; only #{inspect(@parked)} may")

  defp check_start!(name, {:ok, start}, stages) do
    {role, pass} = step(start)

    if Enum.any?(stages, &(&1.role == role and (is_nil(pass) or &1.pass == pass))),
      do: :ok,
      else:
        raise(
          ArgumentError,
          "route #{name} starts at #{inspect(start)}, which its pipeline does not declare"
        )
  end

  defp check_start!(name, :error, _stages),
    do: raise(ArgumentError, "route #{name} names no start:")

  @doc "A route's `start` as a `{role, pass}` step."
  @spec step(atom() | {atom(), atom()} | nil) :: {atom(), atom() | nil} | nil
  def step(nil), do: nil
  def step({role, pass}) when is_atom(role) and is_atom(pass), do: {role, pass}
  def step(role) when is_atom(role), do: {role, nil}
end
