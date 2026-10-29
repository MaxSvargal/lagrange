defmodule Lagrange.Resource.StringLengthCountingTest do
  @moduledoc """
  A `max_length` constraint bounds the value, not its grapheme count.

  ## The bug this is the oracle for

  **CVE-2026-82752**, fixed in `ash` 3.33. Up to 3.32, `Ash.Type.String` and
  `Ash.Type.CiString` measured `max_length` with `String.length/1`, which counts
  **graphemes**. A grapheme is a base character plus an unbounded number of
  combining marks, so `max_length: 64` admitted `"a" <> String.duplicate("\\u0301",
  1_000_000)` -- one grapheme, a megabyte on the wire. The SQL data layers
  counted codepoints the whole time, so the atomic and non-atomic paths did not
  even agree about the same constraint.

  `config :ash, default_string_length_count: :codepoints` in
  `config/config.exs` is what closes it, and the setting is why this test is
  worth having: 3.33 makes it *mandatory* -- a resource will not compile until
  it is set -- but `:mixed` is an accepted value that restores the vulnerable
  counting. Taking the version bump and setting `:mixed` would be a lockfile
  move that mitigated nothing, and nothing else in the suite would notice.

  ## Why it sweeps the resources instead of naming constraints

  The advisory is about every bounded string, so the property reads every
  `max_length` constraint the resources declare and holds for each. An
  attribute added later is covered the day it is added, and a
  `length_count: :graphemes` opt-out on one fails here.

  `Ash.Type.apply_constraints/3` is the subject, not a create action: it is the
  function a changeset casts through and the one the CVE was in, and calling it
  directly needs no tenant or database, so a failure here is about counting.
  """
  use ExUnit.Case, async: true
  # guards: 50cb61043, max_length counted graphemes, so combining marks slipped past
  use ExUnitProperties

  # A combining acute accent: a codepoint that joins the grapheme before it
  # rather than starting one of its own. Any combining mark would do.
  @mark "́"

  # An attribute with a `match` pattern is left out: the generated values are
  # bare letters, which a pattern refuses for its own reason, so either
  # property would pass or fail on the pattern rather than on the count.
  defp bounded_string_attributes do
    for domain <- Lagrange.Config.ash_domains(:lagrange_kernel),
        resource <- Ash.Domain.Info.resources(domain),
        attribute <- Ash.Resource.Info.attributes(resource),
        attribute.type in [Ash.Type.String, Ash.Type.CiString],
        is_integer(attribute.constraints[:max_length]),
        is_nil(attribute.constraints[:match]) do
      {resource, attribute}
    end
  end

  @tag subject: "Lagrange.Tenancy.Tenant/sweep-finds-resources-meant-sweeping"
  test "the sweep finds the resources it is meant to be sweeping" do
    found = bounded_string_attributes() |> Enum.map(fn {r, a} -> {r, a.name} end)

    assert {Lagrange.Tenancy.Tenant, :name} in found
    assert {Lagrange.Accounts.ApiToken, :name} in found

    refute found == [],
           "No resource declares a `max_length` on a string attribute, so every " <>
             "property below is vacuously true. If the constraints really went " <>
             "away, delete this module; do not leave it passing for nothing."
  end

  @tag subject: "Lagrange.Tenancy.Tenant/value-inside-limit-graphemes-outside"
  property "a value inside the limit by graphemes and outside it by codepoints is refused" do
    for {resource, attribute} <- bounded_string_attributes() do
      max = attribute.constraints[:max_length]

      check all(
              base <- string(?a..?z, min_length: 1, max_length: max),
              extra <- integer(1..200),
              max_runs: 50
            ) do
        # `base` is `n` graphemes and `n` codepoints. Hanging marks off its last
        # character adds codepoints without adding graphemes, so this value is
        # `n` graphemes -- inside the limit -- and `n + max + extra` codepoints.
        value = base <> String.duplicate(@mark, max + extra)

        assert String.length(value) <= max
        assert value |> String.to_charlist() |> length() > max

        # `assert pattern = expr, message` silently drops the message and reports a
        # bare `MatchError`; this message is the one failure anyone will read.
        assert match?(
                 {:error, _},
                 Ash.Type.apply_constraints(
                   attribute.type,
                   cast(attribute, value),
                   attribute.constraints
                 )
               ),
               """
               #{inspect(resource)}.#{attribute.name} accepted a value of
               #{value |> String.to_charlist() |> length()} codepoints under a
               `max_length` of #{max}, because it counted the #{String.length(value)}
               graphemes instead. That is CVE-2026-82752. Check that
               `config :ash, default_string_length_count: :codepoints` is still set in
               `config/config.exs` and that this attribute has not taken a
               `length_count: :graphemes` constraint of its own.
               """
      end
    end
  end

  @tag subject: "Lagrange.Tenancy.Tenant/counting-codepoints-does-not-refuse"
  property "counting codepoints does not refuse a value that fits" do
    for {_resource, attribute} <- bounded_string_attributes() do
      max = attribute.constraints[:max_length]

      check all(value <- string(?a..?z, min_length: 1, max_length: max), max_runs: 25) do
        assert {:ok, _} =
                 Ash.Type.apply_constraints(
                   attribute.type,
                   cast(attribute, value),
                   attribute.constraints
                 )
      end
    end
  end

  # `Ash.Type.CiString`'s constraints run against an `%Ash.CiString{}`, not a
  # binary; `Ash.Type.String`'s run against the binary itself.
  defp cast(%{type: Ash.Type.CiString}, value), do: Ash.CiString.new(value)
  defp cast(_attribute, value), do: value
end
