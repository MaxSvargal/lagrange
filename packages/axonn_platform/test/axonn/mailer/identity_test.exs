defmodule Axonn.Mailer.IdentityTest do
  @moduledoc """
  `accounts/FR-006`: the sending identity is configuration with one
  reader, and an unconfigured node raises rather than guessing.

  ## Both directions, and the second is the oracle

  A test that only asserted the configured tuple cannot tell a raise from a
  fallback -- and a fallback is the whole failure: an address this platform
  guessed is an address whose domain does not authorize it, which is what
  receiving mail servers reject. So the unset case is asserted explicitly.

  ⚠️ `async: false`: this module mutates application environment that every
  sender reads.
  """
  # keep:needs-lib-seam -- swaps :identity_from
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
    test "🔒 answers the configured identity" do
      Application.put_env(:axonn, :identity_from, {"Axonn", "noreply@example.test"})

      assert Identity.from() == {"Axonn", "noreply@example.test"}
    end

    test "🔒 raises when nothing is configured" do
      Application.delete_env(:axonn, :identity_from)

      assert_raise RuntimeError, ~r/identity_from` is not set/, fn -> Identity.from() end
    end

    test "🔒 raises rather than accepting a half-configured value" do
      for junk <- [nil, "", {"Axonn", ""}, {"Axonn", nil}, "Axonn <a@b.test>"] do
        Application.put_env(:axonn, :identity_from, junk)

        assert_raise RuntimeError, fn -> Identity.from() end
      end
    end
  end

  describe "parse/1" do
    test "🔒 reads `Name <address>`, and a bare address" do
      assert Identity.parse("Axonn <noreply@example.test>") == {"Axonn", "noreply@example.test"}

      assert Identity.parse("  Axonn  < noreply@example.test > ") ==
               {"Axonn", "noreply@example.test"}

      assert Identity.parse("noreply@example.test") ==
               {"noreply@example.test", "noreply@example.test"}

      assert Identity.parse("<noreply@example.test>") ==
               {"noreply@example.test", "noreply@example.test"}
    end

    # `.env.example` tells the operator to quote the value, since `<` is a
    # shell redirect. systemd and a shell strip the quotes; `docker
    # --env-file` and `provision.sh`'s `env_file_value` hand them through.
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
