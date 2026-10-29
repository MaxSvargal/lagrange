# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.TheLabelToHostnameMapIsInjectiveTest do
  @moduledoc """
  S1 — `routing/FR-042/S1`.

  > When any two distinct claimable labels are compared across every
  > environment purpose, no hostname produced by one equals a hostname produced
  > by the other.

  ## Why a property and not a table of examples

  The claim this grades is what lets **one** unique index — on `label` — stand
  in for uniqueness over production, staging and every development address at
  once. A table of examples would grade the examples. What has to be true is
  that the shape ban leaves no collision anywhere in the space, including the
  cases nobody thought to write down: a label that ends in `-staging` reached by
  a project actually named "Sunny Harbor Staging", a label whose last segment
  happens to be six hexadecimal characters, a development digest that collides
  with a staging suffix.

  So the generator produces labels out of arbitrary DNS-legal segments, keeps
  only the ones `Lagrange.Hosting.Routing.Label.claimable?/1` admits — which is exactly the
  set the `:claim` action will store — and asserts the disjointness over pairs.

  ⚠️ The development digest is generated rather than taken from two sampled
  environment ids. Injectivity has to hold for *every* digest, not for the two
  the sampler happened to draw, and a fixed pair would pass against an
  implementation that only separates the digests it was shown.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  @moduletag scenario: "routing/FR-042/S1"

  alias Lagrange.Hosting.Routing.Label

  # ⚠️ `@moduletag`, not `@tag`: the oracle runs this file under
  # `--only scenario:<id>`, and an untagged test in a selected file does not
  # run — a file executing zero tests is exit 3 rather than a pass.

  property "no two distinct claimable labels produce a shared hostname" do
    check all(
            left <- claimable_label(),
            right <- claimable_label(),
            left != right,
            left_id <- environment_id(),
            right_id <- environment_id()
          ) do
      shared =
        MapSet.intersection(
          MapSet.new(hostnames(left, left_id)),
          MapSet.new(hostnames(right, right_id))
        )

      assert MapSet.size(shared) == 0,
             "#{inspect(left)} and #{inspect(right)} share #{inspect(MapSet.to_list(shared))}"
    end
  end

  # ⚠️ The property above samples two labels independently, so it reaches the
  # dangerous pairs only by coincidence: a collision needs one label to BE the
  # other's qualified form, and two independent draws essentially never produce
  # that. This one builds the adversarial pair on purpose and states the same
  # disjointness over it, which is where the ban is actually load-bearing.
  @tag subject: "Lagrange.Hosting.Routing.Label/label-built-out-of-another"
  property "a label built out of another label's qualified form shares no hostname with it" do
    check all(base <- claimable_label(), digest <- hex(Label.development_hex_length())) do
      # An id whose digest is exactly the generated one, so `base`'s development
      # address is the hostname the second label would take in production.
      colliding_id = digest <> String.duplicate("0", 32 - Label.development_hex_length())

      for {qualified, id} <- [
            {Label.qualify(base, :staging), colliding_id},
            {base <> "-" <> digest, colliding_id}
          ],
          Label.claimable?(qualified) do
        shared =
          MapSet.intersection(
            MapSet.new(hostnames(base, id)),
            MapSet.new(hostnames(qualified, id))
          )

        assert MapSet.size(shared) == 0,
               "#{inspect(base)} and #{inspect(qualified)} share " <>
                 "#{inspect(MapSet.to_list(shared))}"
      end
    end
  end

  # The three addresses one label can produce. Development is a family rather
  # than a single hostname, but the digest is fixed per environment, so one
  # sample per label is the shape a real project has.
  defp hostnames(label, environment_id) do
    [
      Label.qualify(label, :production),
      Label.qualify(label, :staging),
      Label.qualify_development(label, environment_id)
    ]
  end

  defp claimable_label do
    StreamData.filter(raw_label(), &Label.claimable?/1)
  end

  # Segments drawn from the DNS label alphabet, joined with hyphens. Hexadecimal
  # characters are in the alphabet on purpose: the filter above is only
  # meaningful if the generator produces labels it has to reject.
  defp raw_label do
    gen all(
          segments <-
            StreamData.list_of(
              StreamData.string([?a..?z, ?0..?9], min_length: 1, max_length: 8),
              min_length: 1,
              max_length: 4
            )
        ) do
      Enum.join(segments, "-")
    end
  end

  defp environment_id, do: hex(32)

  defp hex(length), do: StreamData.string([?0..?9, ?a..?f], length: length)
end
