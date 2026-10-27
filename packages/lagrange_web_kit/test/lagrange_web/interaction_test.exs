defmodule LagrangeWeb.InteractionTest do
  @moduledoc """
  The registry's rules, expressed as predicates over the whole registry rather
  than as per-entry assertions.

  ## Why predicates and not a table of expected entries

  A per-entry assertion covers an entry when someone remembers to add one. A
  predicate covers it the moment it is added. The difference matters here more
  than usual: FR-003's forced assignments exist precisely for the interactions
  nobody thought carefully about, and a test that has to be extended by the
  same person who wrote the entry is not a check on that person's judgement.

  The compile-time half of the registry's rules lives in `LagrangeWeb.Interaction`
  itself — duplicate keys, missing reasons, slowness vocabulary and contested
  state all fail the build. What is here is what cannot be a build error
  because it is a relationship between fields rather than a malformed one.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- every interaction has one tier, and a destructive one is confirmed
  # guards: unstated -- no two interactions claim one value from different sides

  alias LagrangeWeb.Interaction

  describe "the registry is not vacuous" do
    @tag subject: "LagrangeWeb.Interaction/there-least-entry-tier"
    test "there is at least one entry at every tier" do
      # ⚠️ First, because every predicate below passes trivially over an empty
      # or single-tier registry. This is the test that says the others measured
      # something.
      missing = Enum.filter(Interaction.tiers(), &(Interaction.by_tier(&1) == []))

      assert missing == [],
             """
             No interaction is recorded at #{inspect(missing)}.

             Every predicate in this file, and FR-004's cross-tier predicate in
             the conformance suite, is vacuous for a tier with no entries.
             """
    end

    @tag subject: "LagrangeWeb.Interaction/least-entry-carries-forced-confirmed"
    test "at least one entry carries a forced-confirmed effect" do
      forced = Enum.filter(Interaction.all(), &Interaction.forced_confirmed?/1)

      assert forced != [],
             """
             No entry carries any of #{inspect(Interaction.forced_confirmed_effects())}.

             FR-003's predicate below would then hold over a registry in which
             the rule had never applied to anything — a green that says nothing.
             """
    end
  end

  describe "FR-003 — some tiers are not the author's choice" do
    @tag subject: [
           "LagrangeWeb.Interaction/entry-destroys-data-rebinds-organization",
           "studio/FR-430/S2"
         ]
    test "every entry that destroys data, rebinds the organization, changes public reachability or crosses the revocation boundary is :confirmed" do
      violations =
        Interaction.all()
        |> Enum.filter(&Interaction.forced_confirmed?/1)
        |> Enum.reject(&(&1.tier == :confirmed))

      assert violations == [],
             """
             FR-003 forces `tier: :confirmed` and these entries record something else:

             #{describe(violations)}

             The author's judgement does not reach these. An interaction that
             destroys data, rebinds the session's organization, changes what is
             publicly reachable, or crosses 017's revocation boundary shows a
             result that cannot be taken back by rolling the display back.
             """
    end
  end

  describe "studio/FR-430 and studio/FR-431 — what a registry entry must state" do
    @tag scenario: "studio/FR-430/S3"
    test "no entry's reason gives slowness as the case for its tier" do
      slow = ~w(slow slower slowness expensive costly takes latency laggy)

      offenders =
        for entry <- Interaction.all(),
            words = entry.reason |> String.downcase() |> String.split(~r/[^a-z]+/, trim: true),
            Enum.any?(words, &(&1 in slow)),
            do: entry.key

      assert offenders == [], "reasons citing slowness: #{inspect(offenders)}"
    end

    @tag scenario: "studio/FR-431/S4"
    test "every entry states what holds on the disconnected first render" do
      for entry <- Interaction.all() do
        assert entry.first_render in Interaction.first_render_states(),
               "#{entry.key} states no known first-render state"
      end
    end

    @tag scenario: "studio/FR-432/S1"
    test "only creation, publish and the probe's run are acknowledged, never a delete" do
      acknowledged = Interaction.by_tier(:acknowledged) |> Enum.map(& &1.key) |> Enum.sort()

      assert acknowledged ==
               Enum.sort([
                 :probe_acknowledged_run,
                 :studio_project_or_conversation_creation,
                 :studio_publish
               ])
    end
  end

  describe "FR-011a — a :local entry must not name a value the server also holds" do
    @tag subject: ["LagrangeWeb.Interaction/local-interaction-owned-client", "studio/FR-431/S2"]
    test "every :local interaction is owned by the client" do
      violations = Enum.reject(Interaction.by_tier(:local), &(&1.owner == :client))

      assert violations == [],
             """
             These entries are recorded `:local` and name server-held state:

             #{describe(violations)}

             The client state machine may own presentation — open, collapsed,
             active tab. It may not own a value that also lives in an assign.
             Two owners of one value is the single-source-of-truth rule
             broken from the client side, and it fails in the direction that is
             hardest to see: both owners are right until they disagree, and the
             disagreement surfaces as a control that snaps back for no visible
             reason.

             Either the value belongs to the server — in which case the tier is
             `:optimistic`, not `:local` — or the assign should not exist.
             """
    end

    @tag subject: ["LagrangeWeb.Interaction/no-two-entries-claim-value", "studio/FR-431/S1"]
    test "no two entries claim one value from different sides" do
      # The build already refuses this (`LagrangeWeb.Interaction`'s contested-state
      # check). Asserted here too because the build check is the kind that gets
      # deleted while making an unrelated entry compile, and this is what would
      # notice.
      contested =
        Interaction.all()
        |> Enum.group_by(& &1.state)
        |> Enum.filter(fn {_state, entries} ->
          entries |> Enum.map(& &1.owner) |> Enum.uniq() |> length() > 1
        end)

      assert contested == [],
             "state claimed by both client and server: #{inspect(Enum.map(contested, &elem(&1, 0)))}"
    end
  end

  describe "FR-050…FR-053 — the address holds what the builder is looking at, and nothing more" do
    @tag subject: ["LagrangeWeb.Interaction/no-local-interaction-address-effect", "studio/FR-431/S3"]
    test "no :local interaction has an address effect (FR-012, T041)" do
      # ⚠️ The tier boundary as data: an address change is a round trip
      # (`<.link patch>` locks the control that triggered it), so an interaction
      # that writes to the address is not presentational, however quick.
      #
      # A predicate rather than a per-entry check, so a later cycle that
      # promotes a local control to an address-writing one fails here rather
      # than in review. `AxonnWeb.Browser.WorkspaceTest.LocalTier` asserts the same thing
      # in the browser; this is what makes it true of entries nobody has driven
      # yet.
      violations = Enum.reject(Interaction.by_tier(:local), &(&1.address == :none))

      assert violations == [],
             """
             These entries are recorded `:local` and write to the address:

             #{describe(violations)}

             Either the interaction genuinely costs a round trip -- in which case
             its tier is `:optimistic` at best -- or it should not be touching the
             address.
             """
    end

    @tag subject: "LagrangeWeb.Interaction/entry-records-known-address-effect"
    test "every entry records a known address effect" do
      assert Enum.all?(Interaction.all(), &(&1.address in Interaction.address_effects()))
    end

    @tag subject: "LagrangeWeb.Interaction/address-predicate-not-vacuous"
    test "the address predicate is not vacuous" do
      # Something must actually write to the address, or the rule above holds
      # over a registry in which it never applied.
      assert Enum.any?(Interaction.all(), &(&1.address != :none)),
             "no interaction writes to the address at all, so FR-050…FR-053 are untested by this registry"
    end
  end

  describe "R1 — exactly one tier, and it is a real one" do
    @tag subject: ["LagrangeWeb.Interaction/entry-records-exactly-tier-known", "studio/FR-430/S1"]
    test "every entry records exactly one tier from the known set" do
      violations = Enum.reject(Interaction.all(), &(&1.tier in Interaction.tiers()))
      assert violations == [], describe(violations)
    end

    @tag subject: "LagrangeWeb.Interaction/keys-unique"
    test "keys are unique" do
      keys = Enum.map(Interaction.all(), & &1.key)
      assert keys == Enum.uniq(keys)
    end
  end

  describe "fetch!/1" do
    @tag subject: "LagrangeWeb.Interaction/returns-recorded-entry"
    test "returns the recorded entry" do
      assert %{key: :tab_strip_select, tier: :local} = Interaction.fetch!(:tab_strip_select)
    end

    @tag subject: "LagrangeWeb.Interaction/raises-naming-key-rather-returning"
    test "raises naming the key rather than returning nil" do
      # FR-001's unclassified case. A `nil` here would let a caller treat an
      # unrecorded interaction as an absent one, which is the exact substitution
      # the whole registry exists to refuse.
      assert_raise ArgumentError, ~r/:not_an_interaction/, fn ->
        Interaction.fetch!(:not_an_interaction)
      end
    end
  end

  defp describe([]), do: "  (none)"

  defp describe(entries) do
    Enum.map_join(entries, "\n", fn entry ->
      "  #{inspect(entry.key)} — tier: #{inspect(entry.tier)}, owner: #{inspect(entry.owner)}\n" <>
        "    reason: #{entry.reason}"
    end)
  end
end
