defmodule Lagrange.Hosting.Beam.Reservation do
  @moduledoc """
  The memory a placement reserves for an environment's sandbox
  (`sandbox/FR-288`): the 95th percentile of the last seven days of readings
  with headroom, no less than the floor and no more than the cap; with no
  readings, the floor plus the cold-start allowance.
  """

  alias Lagrange.Hosting.Beam.SandboxSample

  @window_days 7
  @percentile 0.95
  @mib 1024 * 1024

  @type config :: %{
          floor_mb: non_neg_integer(),
          headroom: float(),
          allowance_mb: non_neg_integer()
        }

  @doc "The megabytes to reserve for a 95th percentile of `p95_bytes` (`nil` for none)."
  @spec amount_mb(non_neg_integer() | nil, non_neg_integer(), config()) :: non_neg_integer()
  def amount_mb(nil, cap_mb, %{floor_mb: floor, allowance_mb: allowance}),
    do: min(floor + allowance, cap_mb)

  def amount_mb(p95_bytes, cap_mb, %{floor_mb: floor, headroom: headroom}),
    do:
      p95_bytes |> Kernel./(@mib) |> Kernel.*(1 + headroom) |> ceil() |> max(floor) |> min(cap_mb)

  @doc "The 95th percentile of `environment_id`'s readings in the last seven days, in bytes."
  @spec p95_bytes(Ecto.UUID.t(), DateTime.t()) :: non_neg_integer() | nil
  def p95_bytes(environment_id, now \\ DateTime.utc_now()) do
    readings =
      Ash.Query.for_read(
        SandboxSample,
        :since,
        %{environment_id: environment_id, since: DateTime.add(now, -@window_days, :day)},
        authorize?: false
      )

    case Ash.count!(readings, authorize?: false) do
      0 ->
        nil

      count ->
        readings
        |> Ash.Query.sort(peak_bytes: :asc)
        |> Ash.Query.offset(ceil(@percentile * count) - 1)
        |> Ash.Query.limit(1)
        |> Ash.Query.select([:peak_bytes])
        |> Ash.read_one!(authorize?: false)
        |> Map.fetch!(:peak_bytes)
    end
  end
end
