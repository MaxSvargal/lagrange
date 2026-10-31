defmodule LagrangeWeb.InteractionTelemetryTest do
  @moduledoc """
  What interaction telemetry may and may not carry (FR-094, SC-019,
  Principle VII, roadmap G6).

  ## Why the schema is where this is enforced

  FR-094 wants rollback outcome and the natural implementation attaches the
  refused value: it is right there, it is the most useful diagnostic field, and
  it is **tenant data**. A review can catch that once. A schema catches it every
  time, and the difference is that the schema is still there in eighteen months.
  """
  use ExUnit.Case, async: true

  alias LagrangeWeb.Interaction
  alias LagrangeWeb.Interaction.Telemetry

  setup do
    # Sampled events are not flaky events. The local tier is sampled in
    # production and emitted in full here, so a test that drives a `:local`
    # interaction gets a deterministic result rather than one in a hundred.
    LagrangeTestKit.Config.with_config(:lagrange_web_kit, interaction_telemetry_sample_rate: 1.0)
    ref = make_ref()
    parent = self()

    # The declared list, not a hand-built one, so a
    # renamed event cannot silently stop being watched here.
    :telemetry.attach_many(
      "interaction-telemetry-test-#{inspect(ref)}",
      Telemetry.events(),
      fn event, measurements, metadata, _ ->
        send(parent, {:telemetry, event, measurements, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach("interaction-telemetry-test-#{inspect(ref)}") end)
    :ok
  end

  # ⚠️ Hides the literal's type from the compiler: the type checker proves a
  # string can never match the guard, a warning that is an error under
  # `--warnings-as-errors`.
  #
  # The tests still matter: a call site in `lib` must be rejected at runtime.
  defp opaque(value), do: :erlang.binary_to_term(:erlang.term_to_binary(value))

  defp capture(fun) do
    fun.()

    receive do
      {:telemetry, event, measurements, metadata} -> {event, measurements, metadata}
    after
      100 -> flunk("no telemetry event was emitted")
    end
  end

  describe "T3 — the tier comes from the registry, never from the call site" do
    @tag subject: "LagrangeWeb.Interaction.Telemetry/emitted-tier-recorded"
    test "the emitted tier is the recorded one" do
      entry = Interaction.fetch!(:probe_confirmed_destroy)

      {_event, _m, metadata} =
        capture(fn -> Telemetry.resolved(entry.key, 1, :confirmed_as_sent) end)

      assert metadata.tier == entry.tier
      assert metadata.key == entry.key
      assert metadata.surface == entry.surface
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/there-no-arity-accepts-tier"
    test "there is no arity that accepts a tier" do
      # ⚠️ Structural: a call site *cannot* pass a tier. One that could would
      # report `:optimistic` for something the registry classifies `:confirmed`,
      # and the telemetry would agree with neither the suite nor the registry.
      exported = Telemetry.__info__(:functions) |> Enum.map(&elem(&1, 0))
      assert :resolved in exported

      source =
        Path.join(__DIR__, "../../lib/lagrange_web/interaction/telemetry.ex")
        |> Path.expand()
        |> File.read!()

      refute source =~ ~r/def (responded|resolved|declined)\([^)]*\btier\b/,
             "an emit function takes a tier; it must read one from `LagrangeWeb.Interaction` instead"
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/unregistered-key-raises-rather-emitting"
    test "an unregistered key raises rather than emitting" do
      # FR-001's unclassified case must not be able to hide inside a metric.
      assert_raise ArgumentError, ~r/:not_an_interaction/, fn ->
        Telemetry.resolved(:not_an_interaction, 1, :refused)
      end
    end
  end

  describe "T1 — no authored, refused or confirmed value (Principle VII)" do
    @tag subject: "LagrangeWeb.Interaction.Telemetry/outcome-four-atoms-nothing-finer"
    test "outcome is one of four atoms and nothing finer" do
      assert Telemetry.outcomes() == [:confirmed_as_sent, :confirmed_different, :refused, :failed]

      for outcome <- Telemetry.outcomes() do
        {_e, _m, metadata} =
          capture(fn -> Telemetry.resolved(:probe_optimistic_edit, 1, outcome) end)

        assert metadata.outcome == outcome
      end
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/refused-value-cannot-passed-outcome"
    test "a refused value cannot be passed as an outcome" do
      # ⚠️ The guard is the enforcement. Without it the most natural change in
      # the world -- "let's also record what was refused, just for debugging" --
      # is a one-word edit at a call site and no test would notice.
      assert_raise FunctionClauseError, fn ->
        Telemetry.resolved(:probe_optimistic_edit, 1, opaque("the value the builder typed"))
      end
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/decline-reason-bounded-atom-not"
    test "a decline reason is a bounded atom, not a message" do
      assert_raise FunctionClauseError, fn ->
        Telemetry.declined(
          :probe_optimistic_edit,
          opaque("not connected: could not save 'Acme Ltd'")
        )
      end

      {_e, _m, metadata} =
        capture(fn -> Telemetry.declined(:probe_optimistic_edit, :disconnected) end)

      assert metadata.reason == :disconnected
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/no-event-carries-free-string"
    test "no event carries a free string or an unbounded structure (T5)" do
      for emit <- [
            fn -> Telemetry.responded(:probe_optimistic_edit, 1) end,
            fn -> Telemetry.resolved(:probe_optimistic_edit, 1, :refused) end,
            fn -> Telemetry.declined(:probe_optimistic_edit, :disconnected) end
          ] do
        {_e, measurements, metadata} = capture(emit)

        unbounded =
          Enum.filter(metadata, fn {_k, v} -> is_binary(v) or is_map(v) or is_list(v) end)

        assert unbounded == [],
               """
               Telemetry metadata carries an unbounded field: #{inspect(unbounded)}

               Every field must be an atom or an id. An unbounded field is a
               cardinality problem in the aggregator and a data-leak surface
               here, and this schema needs neither.
               """

        assert Enum.all?(measurements, fn {_k, v} -> is_number(v) end)
      end
    end
  end

  describe "T2 — tenant, project and session, absent rather than defaulted" do
    @tag subject: "LagrangeWeb.Interaction.Telemetry/interaction-inside-tenant-context-carries"
    test "an interaction inside a tenant context carries all three" do
      context = %{tenant_id: "t_1", project_id: "p_1", session_id: "s_1"}

      {_e, _m, metadata} =
        capture(fn ->
          Telemetry.resolved(:probe_optimistic_edit, 1, :confirmed_as_sent, context)
        end)

      assert metadata.tenant_id == "t_1"
      assert metadata.project_id == "p_1"
      assert metadata.session_id == "s_1"
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/interaction-outside-tenant-context-omits"
    test "an interaction outside a tenant context omits them entirely" do
      {_e, _m, metadata} =
        capture(fn -> Telemetry.resolved(:probe_optimistic_edit, 1, :confirmed_as_sent, nil) end)

      for key <- [:tenant_id, :project_id, :session_id] do
        refute Map.has_key?(metadata, key),
               """
               #{inspect(key)} is present as #{inspect(Map.get(metadata, key))} for an
               interaction with no tenant context.

               T2: absent, not defaulted, and `nil` is a default. Every
               aggregator will bucket `nil` into a tenant that operators read as
               real, and a placeholder tenant id in telemetry is the same defect
               as a default tenant in a query -- one layer removed, and Principle
               I admits no ambient default anywhere.
               """
      end
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/partial-context-contributes-only-what"
    test "a partial context contributes only what it has" do
      {_e, _m, metadata} =
        capture(fn ->
          Telemetry.resolved(:probe_optimistic_edit, 1, :confirmed_as_sent, %{tenant_id: "t_1"})
        end)

      assert metadata.tenant_id == "t_1"
      refute Map.has_key?(metadata, :project_id)
    end
  end

  describe "T6 / SC-019 — every classified interaction emits" do
    @tag subject: "LagrangeWeb.Interaction.Telemetry/registry-entry-working-emit-path"
    test "every registry entry has a working emit path, and the tier it carries is its own" do
      # ⚠️ A predicate over the registry, not the handler: the tests above
      # constrain the *shape* of what is emitted, this one *whether* it is
      # emitted for every entry, including one added later that emits nothing.
      silent =
        Enum.reject(Interaction.all(), fn entry ->
          {_e, _m, metadata} = capture(fn -> Telemetry.responded(entry.key, 1) end)
          metadata.key == entry.key and metadata.tier == entry.tier
        end)

      assert silent == [],
             "these entries did not emit an attributable event: #{inspect(Enum.map(silent, & &1.key))}"
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/local-tier-sampled-rather-dropped"
    test "the local tier is sampled rather than dropped" do
      # Emitting nothing is cheaper and loses the only production evidence that
      # FR-010 still holds. Emitting everything drowns the signal on every
      # disclosure toggle. The rate is recorded next to the reasoning in the
      # module rather than buried in config.
      LagrangeTestKit.Config.with_config(:lagrange_web_kit,
        interaction_telemetry_sample_rate: 0.0
      )

      assert Telemetry.responded(:collapsible_collapse, 1) == :sampled_out
      refute_received {:telemetry, _, _, _}

      LagrangeTestKit.Config.with_config(:lagrange_web_kit,
        interaction_telemetry_sample_rate: 1.0
      )

      assert Telemetry.responded(:collapsible_collapse, 1) == :emitted
      # And the rate is a real number in a real range, not a placeholder.
      LagrangeTestKit.Config.without_config(:lagrange_web_kit, [
        :interaction_telemetry_sample_rate
      ])

      rate = Telemetry.sample_rate()

      assert is_number(rate) and rate > 0 and rate <= 1,
             "the default local-tier sample rate is #{inspect(rate)}; dropping the tier entirely loses FR-010's production evidence"
    end

    @tag subject: "LagrangeWeb.Interaction.Telemetry/tier-reaches-server-never-sampled"
    test "a tier that reaches the server is never sampled out" do
      LagrangeTestKit.Config.with_config(:lagrange_web_kit,
        interaction_telemetry_sample_rate: 0.0
      )

      for entry <- Interaction.all(), entry.tier != :local do
        assert Telemetry.responded(entry.key, 1) == :emitted,
               "#{inspect(entry.key)} was sampled out; sampling is the local tier's alone"
      end
    end
  end

  describe "painted/3" do
    test "carries the duration and the three facts" do
      facts = %{kind: :view, copy: false, skeleton: true}
      Telemetry.painted(:studio_view_select, 120, facts)

      assert_received {:telemetry, [:lagrange, :web, :interaction, :painted], %{duration: 120},
                       %{key: :studio_view_select, kind: :view, copy: false, skeleton: true}}
    end

    test "refuses a kind outside the bounded set" do
      assert_raise FunctionClauseError, fn ->
        Telemetry.painted(
          :studio_view_select,
          120,
          %{kind: opaque(:other), copy: false, skeleton: false}
        )
      end
    end
  end
end
