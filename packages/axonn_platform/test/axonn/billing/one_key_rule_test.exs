defmodule Axonn.Billing.OneKeyRuleTest do
  @moduledoc """
  `billing/FR-012`: `AxonnPayments.Key.mode/1` is total and says `:live` only
  for the two live prefixes, and no other module in the platform or its
  packages decides a key's mode by its own prefix match.

  The guard reads the AST, as `Axonn.Design.Reference.OneFetchSeamTest` does:
  a string literal that is exactly one of the four secret-key prefixes is a
  prefix decision, while prose and placeholders that merely contain one are
  not.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias AxonnPayments.Key

  @umbrella Path.expand("../../../../..", __DIR__)
  @prefixes ~w(sk_live_ rk_live_ sk_test_ rk_test_)
  @rule "sdk/axonn_payments/lib/axonn_payments/key.ex"

  describe "billing/FR-012/S2" do
    @tag subject: "Axonn.Billing/mode-1-answers-one-three"
    property "mode/1 answers one of three for every string" do
      check all(value <- StreamData.string(:printable)) do
        assert Key.mode(value) in [:live, :test, :not_a_secret_key]
      end
    end

    @tag subject: "Axonn.Billing/live-prefix-live-test-prefix"
    property "only a live prefix is live, only a test prefix is test" do
      check all(
              prefix <- StreamData.member_of(@prefixes),
              rest <- StreamData.string(:printable),
              noise <- StreamData.string(:printable)
            ) do
        expected = if String.contains?(prefix, "live"), do: :live, else: :test
        assert Key.mode(prefix <> rest) == expected

        unless Enum.any?(@prefixes, &String.starts_with?(noise, &1)),
          do: assert(Key.mode(noise) == :not_a_secret_key)
      end
    end

    @tag subject: "Axonn.Billing/module-rule-matches-secret-key"
    test "no module but the rule matches on a secret-key prefix" do
      offenders =
        ["apps/*/lib/**/*.ex", "packages/*/lib/**/*.ex", "sdk/*/lib/**/*.ex"]
        |> Enum.flat_map(&Path.wildcard(Path.join(@umbrella, &1)))
        |> Enum.map(&Path.relative_to(&1, @umbrella))
        |> Enum.reject(&(&1 == @rule))
        |> Enum.filter(&decides_prefix?(File.read!(Path.join(@umbrella, &1))))

      assert offenders == [],
             "these modules decide a Stripe key's mode themselves; call " <>
               "AxonnPayments.Key.mode/1: #{inspect(offenders)}"

      assert decides_prefix?(File.read!(Path.join(@umbrella, @rule)))
    end

    @tag subject: "Axonn.Billing/scan-sees-shape-claims-see"
    test "the scan sees each shape it claims to see" do
      assert decides_prefix?(~s|def live?("sk_live_" <> _), do: true|)
      assert decides_prefix?(~s|String.starts_with?(key, ["sk_test_", "rk_test_"])|)
      assert decides_prefix?(~s|String.starts_with?(key, ~w(sk_live_ rk_live_))|)

      refute decides_prefix?(~s|@moduledoc "a key starting `sk_live_` is live"|)
      refute decides_prefix?(~s|placeholder = "sk_live_…"|)
    end
  end

  defp decides_prefix?(source) do
    {_, found?} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk(false, fn
        {:sigil_w, _, [{:<<>>, _, [words]}, _]} = node, found? when is_binary(words) ->
          {node, found? or Enum.any?(String.split(words), &(&1 in @prefixes))}

        literal, found? when is_binary(literal) ->
          {literal, found? or literal in @prefixes}

        node, found? ->
          {node, found?}
      end)

    found?
  end
end
