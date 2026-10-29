defmodule Lagrange.Hosting.Routing.PostfixWordsTest do
  @moduledoc """
  The postfix vocabulary is data, so this is a test over data.

  Each rule below is a way the list can be wrong without any code being wrong,
  and each failure is silent in production: a word that is not a DNS label makes
  the walk offer a candidate the registration refuses, a reserved word makes it
  offer one the platform owns, a six-hex word makes it offer one
  `Lagrange.Hosting.Routing.Label` bans, and a duplicate costs the walk an attempt for
  nothing. None of those surface as an error anybody reads -- they surface as a
  project quietly landing on the `<slug>-<8 hex>` tail.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- every postfix word is a valid, unreserved, unique, non-hex label

  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.Label
  alias Lagrange.Hosting.Routing.PostfixWords

  # Any base the walk could append to; the words are graded as the hostname's
  # first label, which is the only position they ever occupy.
  @base "axonn.io"

  @tag subject: "Lagrange.Hosting.Routing.PostfixWords/list-empty"
  test "the list is not empty" do
    # ⚠️ Cheap, and it is what stops every other test here from passing
    # vacuously over `[]`.
    assert PostfixWords.count() > 0
    assert length(PostfixWords.words()) == PostfixWords.count()
  end

  @tag subject: "Lagrange.Hosting.Routing.PostfixWords/every-word-valid-dns-label-reserved"
  test "every word is a valid DNS label and not reserved" do
    # `:derived` is the kind the walk allocates, and the only kind for which
    # `NormalizeHostname` consults the reserved set -- so this one call grades
    # both the label rules and the reserved rule, with no second copy of either
    # list living here to drift from the originals.
    for word <- PostfixWords.words() do
      assert NormalizeHostname.validate(word <> "." <> @base, :derived) == :ok,
             "#{inspect(word)}: #{inspect(NormalizeHostname.validate(word <> "." <> @base, :derived))}"
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.PostfixWords/word-six-hexadecimal-characters"
  test "no word is six hexadecimal characters" do
    # A word like `facade` would make `<slug>-facade` unclaimable: it is exactly
    # the shape a development address has. The walk would offer a candidate the
    # `:claim` validation refuses, and the refusal would look like a race.
    for word <- PostfixWords.words() do
      refute String.length(word) == Label.development_hex_length() and
               String.match?(word, ~r/\A[0-9a-f]+\z/),
             "#{inspect(word)} is #{Label.development_hex_length()} hexadecimal characters"
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.PostfixWords/word-appears-twice"
  test "no word appears twice" do
    duplicates =
      PostfixWords.words()
      |> Enum.frequencies()
      |> Enum.filter(fn {_word, count} -> count > 1 end)
      |> Enum.map(&elem(&1, 0))

    assert duplicates == []
  end
end
