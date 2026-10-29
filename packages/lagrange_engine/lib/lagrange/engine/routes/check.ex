defmodule Lagrange.Engine.Routes.Check do
  @moduledoc """
  The compile-time checks on a route table (`agents/FR-282`): every route
  starts at a step of the pipeline that declares it, only a parked route
  starts at none, and a route declares nothing but `start` and `parked`.
  """
  @moduledoc tier: :internal

  @doc """
  Returns a pipeline's `routes`, each a name with its start, when every start
  is one of `stages` or the route is one of `parked`; raises `ArgumentError`
  naming the fault.
  """
  @spec check!(%{atom() => term()}, [Lagrange.Engine.Pipeline.Stage.t()], [atom()]) ::
          %{atom() => term()}
  def check!(routes, stages, parked) when is_map(routes) do
    Enum.each(routes, fn {name, start} -> check_start!(name, {:ok, start}, stages, parked) end)
    routes
  end

  defp check_start!(name, {:ok, nil}, _stages, parked) do
    if name in parked,
      do: :ok,
      else: raise(ArgumentError, "route #{name} starts at no stage; only a parked route may")
  end

  defp check_start!(name, {:ok, start}, stages, _parked) do
    {role, pass} = step(start)

    if Enum.any?(stages, &(&1.role == role and (is_nil(pass) or &1.pass == pass))),
      do: :ok,
      else:
        raise(
          ArgumentError,
          "route #{name} starts at #{inspect(start)}, which its pipeline does not declare"
        )
  end

  defp check_start!(name, :error, _stages, _parked),
    do: raise(ArgumentError, "route #{name} names no start:")

  @doc "A route's `start` as a `{role, pass}` step."
  @spec step(atom() | {atom(), atom()} | nil) :: {atom(), atom() | nil} | nil
  def step(nil), do: nil
  def step({role, pass}) when is_atom(role) and is_atom(pass), do: {role, pass}
  def step(role) when is_atom(role), do: {role, nil}
end
