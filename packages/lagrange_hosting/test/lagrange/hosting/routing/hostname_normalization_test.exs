defmodule Lagrange.Hosting.Routing.HostnameNormalizationTest do
  @moduledoc """
  Normalisation is idempotent and its output is always DNS-valid (006 T012,
  research R8).

  ## Generated input, not examples

  The failure guarded against is a hostname that normalises to something
  different on the second application: two spellings of one hostname could then
  occupy two rows of the unique index, routing one public name to two tenants.
  An example table only catches the spellings someone thought of.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties
  # guards: unstated -- hostname normalisation is idempotent and yields only DNS-valid names

  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname

  # Includes the characters that break things: uppercase, trailing dots,
  # whitespace, underscores, unicode, and empty labels.
  @alphabet String.graphemes("abzAZ09-._ \t~é")

  defp hostnames, do: @alphabet |> member_of() |> list_of(max_length: 40) |> map(&Enum.join/1)

  describe "idempotence (T012)" do
    @tag subject: "Lagrange.Hosting.Routing.Changes.NormalizeHostname.normalize/1/idempotent"
    property "normalising twice equals normalising once" do
      check all(hostname <- hostnames(), max_runs: 2_000) do
        once = NormalizeHostname.normalize(hostname)
        assert NormalizeHostname.normalize(once) == once
      end
    end
  end

  describe "validity (T012, R8)" do
    @tag subject:
           "Lagrange.Hosting.Routing.Changes.NormalizeHostname.validate/2/valid-is-canonical"
    property "anything validate/2 accepts is unchanged by normalisation" do
      # A hostname that passes validation is already canonical, so what the
      # index stores can never normalise further.
      check all(hostname <- hostnames(), max_runs: 2_000) do
        if NormalizeHostname.validate(hostname) == :ok,
          do: assert(NormalizeHostname.normalize(hostname) == hostname)
      end
    end

    @tag subject:
           "Lagrange.Hosting.Routing.Changes.NormalizeHostname/rejects-rather-than-repairs-cases-would-merge"
    test "rejects rather than repairs the cases that would merge two names" do
      # Each of these is a name that could be "fixed" into a different valid
      # hostname. Repairing would attach a tenant to a domain they did not ask
      # for, and possibly do not control.
      for bad <- ["under_score.com", "a..b.com", "-lead.com", "trail-.com", "é.com", ""] do
        assert {:error, _} = NormalizeHostname.validate(NormalizeHostname.normalize(bad)),
               "#{inspect(bad)} should be rejected, not normalised into validity"
      end
    end

    @tag subject:
           "Lagrange.Hosting.Routing.Changes.NormalizeHostname/accepts-forms-differ-only-case-spacing-root"
    test "accepts the forms that differ only in case, spacing, or root dot" do
      for variant <- ["Example.COM", "  example.com  ", "example.com.", "EXAMPLE.COM."] do
        assert NormalizeHostname.normalize(variant) == "example.com"
      end
    end

    @tag subject:
           "Lagrange.Hosting.Routing.Changes.NormalizeHostname/enforces-rfc-1035-length-limits"
    test "enforces the RFC 1035 length limits" do
      long_label = String.duplicate("a", 64)
      assert {:error, message} = NormalizeHostname.validate("#{long_label}.com")
      assert message =~ "63"

      # 253 total. Built from valid 63-char labels so length is the only fault.
      long_name = Enum.map_join(1..5, ".", fn _ -> String.duplicate("a", 63) end)
      assert {:error, message} = NormalizeHostname.validate(long_name)
      assert message =~ "253"
    end

    @tag subject:
           "Lagrange.Hosting.Routing.Changes.NormalizeHostname/reserved-labels-rejected-derived-addresses-only"
    test "reserved labels are rejected for derived addresses only" do
      # A tenant's own domain may legitimately be `www.their-company.com`;
      # refusing it would reject the commonest custom domain there is.
      for label <- ~w(www api admin studio) do
        assert {:error, _} = NormalizeHostname.validate("#{label}.example.com", :derived)
        assert :ok = NormalizeHostname.validate("#{label}.example.com", :custom)
      end
    end
  end
end
