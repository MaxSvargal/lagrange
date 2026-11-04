defmodule Lagrange.ModelAccess.Bounds do
  @moduledoc """
  Operational bounds on reaching a model, defined by the platform rather than by
  a backend.

  Two independent bounds; neither is derived from the other:

  - `no_output_deadline_ms/0` is the silence deadline: how long an
    invocation may produce nothing. It resets on output and belongs to the
    driver.
  - `stage_ceiling_ms/1` is the wall-clock ceiling: how long a stage may
    take in total, however busy. It belongs to the dispatcher, set per role.

  Never use the silence deadline as a wall clock: a stage streaming
  continuously would be killed for a deadline it never approached.

  Raising `no_output_deadline_ms/0` also widens every staleness sweep built
  on it, `Lagrange.Engine.Run.default_stale_before/0` among them; give a build
  room via the ceiling.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Role

  @default_no_output_deadline_ms 600_000

  # The wall-clock ceiling per role, in milliseconds. Generous for the two
  # building roles, so it never fires on a build that is working. Not a list
  # of all roles: the role vocabulary is declared only in `Lagrange.Engine.Role`.
  @building_stage_ceiling_ms 14_400_000
  @short_stage_ceiling_ms 1_800_000
  @building_roles [:coder, :verifier]

  @doc """
  The deadline after which a silent backend is terminated, in milliseconds.
  Configurable.

  The default is generous: a harness legitimately goes quiet during a long
  model call or slow tool, and a shorter deadline would record normal
  operation as `:unresponsive`.
  """
  @spec no_output_deadline_ms() :: pos_integer()
  def no_output_deadline_ms do
    Keyword.get(configured(), :no_output_deadline_ms, @default_no_output_deadline_ms)
  end

  @doc "The stated default, for tests and for prose that would otherwise restate it."
  @spec default_no_output_deadline_ms() :: pos_integer()
  def default_no_output_deadline_ms, do: @default_no_output_deadline_ms

  @doc """
  How long a stage of `role` may take in total, in milliseconds.

  The dispatcher's bound, and the one an operator raises when a build is
  genuinely bigger. Per role, overridable for any subset:

      config :lagrange_model_access, Lagrange.ModelAccess.Bounds,
        stage_ceiling_ms: [coder: 28_800_000]

  Raises for a role not in `Lagrange.Engine.Role`, rather than handing it a
  default.
  """
  @spec stage_ceiling_ms(atom()) :: pos_integer()
  def stage_ceiling_ms(role) when is_atom(role) do
    if role in Role.values() do
      configured()
      |> Keyword.get(:stage_ceiling_ms, [])
      |> Keyword.get(role, default_stage_ceiling_ms(role))
    else
      raise ArgumentError,
            "no stage ceiling is declared for role #{inspect(role)}. A ceiling is only " <>
              "defined for members of Lagrange.Engine.Role, and a stage with no wall clock " <>
              "is not bounded at all."
    end
  end

  @doc "The stated ceilings, for tests and for prose that would otherwise restate them."
  @spec default_stage_ceilings() :: keyword(pos_integer())
  def default_stage_ceilings do
    Enum.map(Role.values(), &{&1, default_stage_ceiling_ms(&1)})
  end

  defp default_stage_ceiling_ms(role) when role in @building_roles,
    do: @building_stage_ceiling_ms

  defp default_stage_ceiling_ms(_role), do: @short_stage_ceiling_ms

  defp configured, do: Lagrange.ModelAccess.Config.of(__MODULE__)
end
