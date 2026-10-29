defmodule Lagrange.Promoted.ConfigureAgentsFromTheAdmin.ProfilesResolveTest do
  @moduledoc """
  Promoted out of the archived change configure-agents-from-the-admin.

  What a stage runs with resolves from layers over the shipped defaults
  (`agents/FR-275`), climbs the ladder per attempt (`agents/FR-276`), names
  each field's source (`agents/FR-277`) and never exceeds the plan's cap
  (`model-access/FR-029`).

  Graded over `%Context{}` fixtures and `Profiles.resolve/2` alone: no
  database, no launch. The expected values come from the scenarios' own
  words.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Context
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.LoadedLayer

  @tenant "7b0e8c56-0000-4000-8000-000000000001"
  @other "7b0e8c56-0000-4000-8000-000000000002"

  @tiers %{
    fast: %{model: "claude-haiku-4-5-20251001", provider: :anthropic, version: 1},
    balanced: %{model: "claude-sonnet-5-5", provider: :anthropic, version: 1},
    reasoning: %{model: "claude-opus-5-5", provider: :anthropic, version: 1}
  }

  defp layer(scope, key, subject, settings, version \\ 1),
    do: %LoadedLayer{
      scope: scope,
      scope_key: key,
      subject: subject,
      settings: settings,
      version: version
    }

  defp context(fields), do: struct(%Context{tiers: @tiers, plan: :paid}, fields)

  defp efforts(ladder), do: Enum.map(ladder, & &1.effort)

  describe "a tenant overrides one field" do
    setup do
      layers = [
        layer(:global, nil, "coder", %{"tier" => "balanced", "ladder" => ["medium", "high"]}),
        # Both tenants are on the paid plan, whose layer restates `balanced`: a
        # tenant layer outranks its plan's.
        layer(:plan, "paid", "coder", %{"tier" => "balanced"}),
        layer(:tenant, @tenant, "coder", %{"tier" => "reasoning"})
      ]

      %{layers: layers}
    end

    @tag subject: "Lagrange.Engine.Profiles/that-tenant-coder-runs-on"
    test "that tenant's coder runs on reasoning with ladder medium, high", %{layers: layers} do
      resolved = Profiles.resolve("coder.execute", context(layers: layers, tenant_id: @tenant))

      assert resolved.tier == :reasoning
      assert resolved.model == "claude-opus-5-5"
      assert efforts(resolved.profile.ladder) == ["medium", "high"]
      assert resolved.provenance.tier.scope == :tenant
      assert resolved.provenance.ladder.scope == :global
    end

    @tag subject: "Lagrange.Engine.Profiles/every-other-tenant-coder-runs"
    test "every other tenant's coder runs on balanced", %{layers: layers} do
      resolved = Profiles.resolve("coder.execute", context(layers: layers, tenant_id: @other))

      assert resolved.tier == :balanced
      assert resolved.model == "claude-sonnet-5-5"
      assert efforts(resolved.profile.ladder) == ["medium", "high"]
    end
  end

  describe "no registry, the shipped pipeline" do
    @tag subject: "Lagrange.Engine.Profiles.Defaults/unreadable-registry-resolves-to-shipped"
    test "an unreadable registry resolves to the shipped defaults and says so" do
      for subject <- [
            "briefer.brief.execute",
            "coder.execute",
            "verifier.plan",
            "verifier.execute"
          ],
          attempt <- 1..3 do
        resolved = Profiles.resolve(subject, Context.unavailable(attempt: attempt))
        shipped = Defaults.for(subject)

        assert resolved.registry == :unavailable
        assert resolved.tier == shipped.tier
        assert resolved.max_turns == shipped.max_turns
        assert resolved.tools == shipped.tools
        assert resolved.model == Defaults.tiers().balanced.model

        assert Enum.all?(resolved.provenance, fn {_field, source} ->
                 source.version == :default
               end)
      end
    end
  end

  describe "a coder repair climbs" do
    @tag subject: "Lagrange.Engine.Profiles/three-coder-attempts-run-at"
    test "the three coder attempts run at medium, high, and high on reasoning" do
      ladder = [
        %{"effort" => "medium"},
        %{"effort" => "high"},
        %{"effort" => "high", "tier" => "reasoning"}
      ]

      layers = [layer(:global, nil, "coder", %{"tier" => "balanced", "ladder" => ladder})]

      launched =
        for attempt <- 1..3 do
          resolved = Profiles.resolve("coder.execute", context(layers: layers, attempt: attempt))
          {resolved.effort, resolved.tier}
        end

      assert launched == [{"medium", :balanced}, {"high", :balanced}, {"high", :reasoning}]

      # The last rung repeats.
      assert Profiles.resolve("coder.execute", context(layers: layers, attempt: 7)).tier ==
               :reasoning
    end
  end

  describe "a clamped field says so" do
    @tag subject: "Lagrange.Engine.Profiles/free-tenant-coder-asking-for"
    test "a free tenant's coder asking for reasoning runs on balanced, naming layer and cap" do
      layers = [layer(:tenant, @tenant, "coder", %{"tier" => "reasoning"}, 3)]
      cap = %{plan: :free, max_tier: :balanced, max_effort: "max", version: 2}

      resolved =
        Profiles.resolve(
          "coder.execute",
          context(layers: layers, tenant_id: @tenant, plan: :free, cap: cap)
        )

      assert resolved.tier == :balanced
      assert resolved.model == "claude-sonnet-5-5"

      source = resolved.provenance.tier

      assert {source.scope, source.scope_key, source.subject, source.version} ==
               {:tenant, @tenant, "coder", 3}

      assert source.clamped_from == :reasoning
      assert source.cap == %{plan: :free, version: 2}

      assert %{"tier" => %{"scope" => "tenant", "version" => 3, "clamped_from" => "reasoning"}} =
               Profiles.provenance_json(resolved)
    end
  end

  describe "a free plan cannot climb past its cap" do
    @tag subject: "Lagrange.Engine.Profiles/rung-asking-for-max-launches"
    test "a rung asking for max launches at high under a high cap" do
      layers = [layer(:global, nil, "coder", %{"ladder" => ["medium", "high", "max"]})]
      cap = %{plan: :free, max_tier: :reasoning, max_effort: "high", version: 1}
      base = [layers: layers, tenant_id: @tenant, plan: :free, cap: cap]

      assert Profiles.resolve("coder.execute", context(base ++ [attempt: 3])).effort == "high"
      assert Profiles.resolve("coder.execute", context(base ++ [attempt: 1])).effort == "medium"
    end
  end
end
