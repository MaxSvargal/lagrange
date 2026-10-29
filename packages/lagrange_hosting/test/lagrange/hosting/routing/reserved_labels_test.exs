defmodule Lagrange.Hosting.Routing.ReservedLabelsTest do
  @moduledoc """
  One reserved set, read by both callers.

  The failure this prevents is a second copy: the allocator walks past a word
  the validator does not refuse, or the reverse. Both directions are silent --
  the first hands a tenant a hostname the platform's operators read as theirs,
  the second makes allocation offer a candidate the write then rejects, which
  looks exactly like a lost race.

  So these tests do not assert *which* words are reserved -- that list is
  allowed to grow. They assert that both answers come from the same declaration,
  by driving each word through the other caller.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the allocator and the validator read one reserved-label set

  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname

  @base "axonn.io"

  @tag subject: "Lagrange.Hosting.Routing.Derive/set-empty-words-themselves-valid-labels"
  test "the set is not empty and the words are themselves valid labels" do
    # A reserved word that is not a legal DNS label could never have been
    # allocated anyway, so it would be a word doing nothing.
    refute Enum.empty?(NormalizeHostname.reserved_labels())

    for word <- NormalizeHostname.reserved_labels() do
      assert String.match?(word, ~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?\z/),
             "#{inspect(word)} is not a valid DNS label"
    end
  end

  @tag subject:
         "Lagrange.Hosting.Routing.Derive/every-reserved-word-allocator-skips-validator-refuses"
  test "every reserved word the allocator skips is one the validator refuses" do
    for word <- NormalizeHostname.reserved_labels() do
      assert NormalizeHostname.reserved_label?(word),
             "#{inspect(word)} is in the list but the allocator would not skip it"

      assert {:error, _message} = NormalizeHostname.validate(word <> "." <> @base, :derived)
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.Derive/word-outside-set-refused-neither"
  test "a word outside the set is refused by neither" do
    refute NormalizeHostname.reserved_label?("sunny-harbor")
    assert NormalizeHostname.validate("sunny-harbor." <> @base, :derived) == :ok
  end

  @tag subject:
         "Lagrange.Hosting.Routing.Derive/design-frame-namespace-reserved-allocation-but-writer"
  test "the design-frame namespace is reserved from allocation but not from the writer" do
    # ⚠️ Asymmetric on purpose: `Lagrange.Hosting.Routing.Derive.frame_hostname/2` writes
    # `frames-<32 hex>` through this validation, so banning the prefix here
    # would refuse its own output. A tenant must still never be *allocated* one.
    assert NormalizeHostname.reserved_label?("frames-0123456789abcdef0123456789abcdef")

    assert NormalizeHostname.validate(
             "frames-0123456789abcdef0123456789abcdef." <> @base,
             :derived
           ) == :ok
  end

  @tag subject:
         "Lagrange.Hosting.Routing.Derive/reserved-set-covers-labels-platform-itself-answers"
  test "the reserved set covers the labels the platform itself answers on" do
    # Not the whole list -- it may grow -- but the ones whose absence would hand
    # a tenant a hostname the platform serves today or is one deployment from
    # serving.
    for word <- ~w(www api admin studio app auth login docs status frames) do
      assert NormalizeHostname.reserved_label?(word), "#{inspect(word)} is not reserved"
    end
  end
end
