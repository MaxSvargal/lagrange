defmodule LagrangeWeb.Interaction.Telemetry do
  @moduledoc """
  Telemetry for classified interactions.

  Record the outcome, never the value: `outcome` is one of four atoms and
  `reason` is a bounded atom rather than a message.

  ## Events

  | Event | Measurements | Metadata |
  |---|---|---|
  | `[:lagrange, :web, :interaction, :responded]` | `duration` | `key`, `tier`, `surface`, and the context |
  | `[:lagrange, :web, :interaction, :resolved]` | `duration` | above, plus `outcome` |
  | `[:lagrange, :web, :interaction, :declined]` | — | above, plus `reason` |
  | `[:lagrange, :web, :interaction, :painted]` | `duration` | above, plus `kind`, `copy`, `skeleton` |

  `tier` comes from the `LagrangeWeb.Interaction` registry: callers pass a key,
  never a tier.

  ## Absent, never defaulted

  Outside a tenant context (the probe), `tenant_id`, `project_id` and
  `session_id` are absent from the metadata, not `nil`: aggregators bucket
  `nil` into a tenant operators read as real.

  ## Sampling the local tier

  A `:local` interaction fires on every disclosure toggle, so it is sampled at
  `#{inspect(Application.compile_env(:lagrange_web_kit, :interaction_telemetry_sample_rate, 0.01))}`
  by default. Configure with `:interaction_telemetry_sample_rate`; the suite
  sets it to `1.0`.

  ## Gaps

  * A truly `:local` interaction never reaches the server, so it cannot emit.
  """

  alias LagrangeWeb.Interaction

  @prefix [:lagrange, :web, :interaction]

  # The four resolution cases, and nothing finer. A fifth value, or a string,
  # is where the refused value would eventually leak in.
  @outcomes [:confirmed_as_sent, :confirmed_different, :refused, :failed]

  # Bounded atoms, not messages. A free-text reason is an unbounded field that
  # will eventually carry a value someone interpolated into it.
  @decline_reasons [:disconnected, :reconnecting, :revoked]

  @paint_kinds [:view, :conversation]

  @default_sample_rate 0.01

  @doc "The permitted `outcome` values."
  def outcomes, do: @outcomes

  @doc """
  Every event this module emits, so handlers can attach without duplicating
  the list.
  """
  @spec events() :: [[atom()]]
  def events, do: Enum.map([:responded, :resolved, :declined, :painted], &(@prefix ++ [&1]))

  @doc """
  The sample rate for `:local`-tier events: a judgement of signal against
  volume. See the moduledoc.
  """
  def sample_rate do
    Lagrange.Config.get_env(
      :lagrange_web_kit,
      :interaction_telemetry_sample_rate,
      @default_sample_rate
    )
  end

  @doc """
  Emits `[:lagrange, :web, :interaction, :responded]` for `key`.

  `duration` is in native time units. `context` is a scope, or `nil` outside a
  tenant context.
  """
  def responded(key, duration, context \\ nil) do
    emit(:responded, key, %{duration: duration}, %{}, context)
  end

  @doc """
  Emits `[:lagrange, :web, :interaction, :resolved]` for `key`, with one of
  `outcomes/0`.
  """
  def resolved(key, duration, outcome, context \\ nil) when outcome in @outcomes do
    emit(:resolved, key, %{duration: duration}, %{outcome: outcome}, context)
  end

  @doc """
  Emits `[:lagrange, :web, :interaction, :declined]` for `key`, with its reason.
  """
  def declined(key, reason, context \\ nil) when reason in @decline_reasons do
    emit(:declined, key, %{}, %{reason: reason}, context)
  end

  @doc """
  Emits `[:lagrange, :web, :interaction, :painted]` for `key`: what the browser
  measured from the press to the first paint of the answer, in native time units.
  """
  def painted(
        key,
        duration,
        %{kind: kind, copy: copy, skeleton: skeleton} = facts,
        context \\ nil
      )
      when kind in @paint_kinds and is_boolean(copy) and is_boolean(skeleton) do
    emit(
      :painted,
      key,
      %{duration: duration},
      Map.take(facts, [:kind, :copy, :skeleton]),
      context
    )
  end

  defp emit(event, key, measurements, extra, context) do
    # `fetch!/1`: an unregistered key raises rather than hiding an
    # unclassified interaction inside a metric.
    entry = Interaction.fetch!(key)

    if emit?(entry) do
      metadata =
        %{key: entry.key, tier: entry.tier, surface: entry.surface}
        |> Map.merge(extra)
        |> Map.merge(context_metadata(context))

      :telemetry.execute(@prefix ++ [event], measurements, metadata)
      :emitted
    else
      :sampled_out
    end
  end

  defp emit?(%{tier: :local}), do: :rand.uniform() <= sample_rate()
  defp emit?(_entry), do: true

  # Absent, never defaulted; see the moduledoc.
  defp context_metadata(nil), do: %{}

  defp context_metadata(context) do
    %{
      tenant_id: fetch_context(context, :tenant_id),
      project_id: fetch_context(context, :project_id),
      session_id: fetch_context(context, :session_id)
    }
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end

  defp fetch_context(context, key) when is_map(context), do: Map.get(context, key)
  defp fetch_context(_context, _key), do: nil
end
