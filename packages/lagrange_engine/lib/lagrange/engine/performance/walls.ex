defmodule Lagrange.Engine.Performance.Walls do
  @moduledoc """
  `RunWall.wall_performance`: per role and wall code, the walls detected in
  `[from, to)` and the count of distinct stages that hit them
  (`agents/FR-292`). A wall with no stage is reported under role `nil`.

  The codes met in the period are read first (one distinct read, bounded by
  the code table), then every figure is one aggregate of a single
  `Ash.aggregate`, so the database groups them in one `SELECT`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Lagrange.Engine.Performance
  alias Lagrange.Engine.Role
  alias Lagrange.Engine.RunWall

  @impl true
  def run(input, _opts, context) do
    %{from: from, to: to} = input.arguments
    opts = Performance.read_opts(context)

    in_period =
      RunWall
      |> Ash.Query.filter(detected_at >= ^from and detected_at < ^to)
      |> Performance.of_origins(:via_run, Performance.origins(input.arguments))

    with {:ok, codes} <- codes(in_period, opts),
         {:ok, figures} <- figures(in_period, codes, opts) do
      {:ok,
       for role <- roles(),
           code <- codes,
           figures[name(role, code, :walls)] > 0 do
         %{
           role: role,
           code: code,
           walls: figures[name(role, code, :walls)],
           stages: figures[name(role, code, :stages)]
         }
       end}
    end
  end

  defp codes(in_period, opts) do
    in_period
    |> Ash.Query.distinct(:code)
    |> Ash.Query.select([:code])
    |> Ash.read(opts)
    |> case do
      {:ok, rows} -> {:ok, rows |> Enum.map(& &1.code) |> Enum.sort()}
      error -> error
    end
  end

  defp figures(_in_period, [], _opts), do: {:ok, %{}}

  defp figures(in_period, codes, opts) do
    aggregates =
      for role <- roles(), code <- codes, figure <- [:walls, :stages] do
        filter =
          if role,
            do: expr(code == ^code and stage.role == ^role),
            else: expr(code == ^code and is_nil(stage_id))

        case figure do
          :walls ->
            {name(role, code, :walls), :count, query: [filter: filter]}

          :stages ->
            {name(role, code, :stages), :count,
             field: :stage_id, uniq?: true, query: [filter: filter]}
        end
      end

    Ash.aggregate(in_period, aggregates, opts)
  end

  defp roles, do: [nil | Role.values()]

  # ⚠️ Codes are atoms already, from the table in `Lagrange.Engine.Walls` and the
  # invariant rules; the names built from them are as bounded as they are.
  defp name(role, code, figure), do: :"#{role || "none"}__#{code}__#{figure}"
end
