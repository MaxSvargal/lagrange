defmodule Axonn.Mailer.IdentityTest do
  @moduledoc """
  `accounts/FR-006`: the sending identity is configuration with one
  reader, and an unconfigured node raises rather than guessing.

  ## Both directions, and the second is the oracle

  A test that only asserted the configured tuple cannot tell a raise from a
  fallback -- and a fallback is the whole failure: an address this platform
  guessed is an address whose domain does not authorize it, which is what
  receiving mail servers reject. So the unset case is asserted explicitly.
  """
  # Sync: swaps the node-wide :identity_from every sender reads.
  use ExUnit.Case, async: false

  alias Axonn.Mailer.Identity

  setup do
    previous = Application.get_env(:axonn, :identity_from)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, :identity_from, previous),
        else: Application.delete_env(:axonn, :identity_from)
    end)

    :ok
  end

  describe "from/0" do
    @tag subject: "Axonn.Mailer.Identity/answers-configured-identity"
    test "🔒 answers the configured identity" do
      Application.put_env(:axonn, :identity_from, {"Axonn", "noreply@example.test"})

      assert Identity.from() == {"Axonn", "noreply@example.test"}
    end

    @tag subject: "Axonn.Mailer.Identity/raises-nothing-configured"
    test "🔒 raises when nothing is configured" do
      Application.delete_env(:axonn, :identity_from)

      assert_raise RuntimeError, ~r/identity_from` is not set/, fn -> Identity.from() end
    end

    @tag subject: "Axonn.Mailer.Identity/raises-rather-accepting-half-configured"
    test "🔒 raises rather than accepting a half-configured value" do
      for junk <- [nil, "", {"Axonn", ""}, {"Axonn", nil}, "Axonn <a@b.test>"] do
        Application.put_env(:axonn, :identity_from, junk)

        assert_raise RuntimeError, fn -> Identity.from() end
      end
    end
  end

  describe "parse/1" do
    @tag subject: "Axonn.Mailer.Identity/reads-name-address-bare-address"
    test "🔒 reads `Name <address>`, and a bare address" do
      assert Identity.parse("Axonn <noreply@example.test>") == {"Axonn", "noreply@example.test"}

      assert Identity.parse("  Axonn  < noreply@example.test > ") ==
               {"Axonn", "noreply@example.test"}

      assert Identity.parse("noreply@example.test") ==
               {"noreply@example.test", "noreply@example.test"}

      assert Identity.parse("<noreply@example.test>") ==
               {"noreply@example.test", "noreply@example.test"}
    end

    @tag subject: "Axonn.Mailer.Identity/drops-one-pair-quotes-loader"
    test "🔒 drops one pair of quotes a loader left around the value" do
      for quote <- [~s("), "'"] do
        assert Identity.parse("#{quote}Axonn <noreply@example.test>#{quote}") ==
                 {"Axonn", "noreply@example.test"}

        assert Identity.parse("#{quote}noreply@example.test#{quote}") ==
                 {"noreply@example.test", "noreply@example.test"}
      end
    end
  end
end
