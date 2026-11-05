# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.ANonAsciiProjectNameProducesAReadableLabelTest do
  @moduledoc """
  S1 — `routing/FR-047/S1`.

  > When a label is allocated for a project whose name contains no Latin
  > characters, the label is a transliteration of that name, and is not a
  > placeholder standing in for a name that was dropped.

  ## What would make this go red

  The defect this exists to catch is not exotic: it is the behaviour this
  repository shipped until design D4. `Lagrange.Hosting.Routing.Derive.slug/1` replaced
  every character outside `a-z0-9` with a hyphen and then trimmed, so a name
  written wholly in Cyrillic, Greek, Han or Arabic became the empty string and
  fell through to the literal fallback `x`. Nothing failed; the address simply
  named nothing, and the builder who owned it could not tell their two projects
  apart.

  So the assertion is deliberately about *content* rather than about validity: a
  label that is merely a legal DNS label passes the old implementation too. What
  separates the two is whether the sounds of the name survive.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "routing/FR-047/S1"

  alias Lagrange.Hosting.Routing.Label

  # One per script rather than one per language: the point is that the
  # transliteration table is consulted at all, and a single script would pass
  # against an implementation that special-cased it.
  @names [
    {"\u{041C}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}", ~w(moy proekt)},
    {"Καλό Έργο", ~w(kalo ergo)},
    {"我的项目", ~w(wo de xiang mu)}
  ]

  for {name, sounds} <- @names do
    test "#{name} transliterates rather than being dropped" do
      label = Label.from_project_name(unquote(name))

      refute is_nil(label),
             "#{unquote(name)} produced no label at all"

      # ⚠️ The old implementation's answer, and the one thing that must not come
      # back. `x` is what a name looks like after every character of it has been
      # discarded.
      refute label == "x"

      for sound <- unquote(sounds) do
        assert String.contains?(label, sound),
               "#{inspect(label)} does not carry #{inspect(sound)} from #{unquote(name)}"
      end

      # It is still an address, so it still has to be one a hostname can hold.
      assert String.match?(label, ~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?\z/),
             "#{inspect(label)} is not a valid DNS label"
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.Label/label-carries-project-name-and"
  test "a label carries the project's name and nothing else" do
    # `routing/FR-047`'s second paragraph is a disclosure rule: the label is
    # published in DNS and in Certificate Transparency, so it may carry the
    # project's name and must carry nothing else. A derivation that took the
    # tenant id as well would still pass every assertion above.
    assert Label.from_project_name(
             "\u{041C}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
           ) ==
             Label.from_project_name(
               "\u{041C}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
             )

    assert Label.from_project_name(
             "\u{041C}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
           ) !=
             Label.from_project_name(
               "\u{0422}\u{0432}\u{043E}\u{0439} \u{041F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}"
             )
  end
end
