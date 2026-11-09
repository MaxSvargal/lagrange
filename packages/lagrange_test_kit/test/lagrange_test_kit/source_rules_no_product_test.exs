defmodule LagrangeTestKit.SourceRulesNoProductTest do
  use ExUnit.Case, async: true

  @rules Path.expand("../../lib/lagrange_test_kit/source_rules", __DIR__)
  @app_path ~r{apps/([a-z][a-z0-9_]*)}

  defp named_apps(source) do
    for {text, line} <- source |> String.split("\n") |> Enum.with_index(1),
        [_, app] <- Regex.scan(@app_path, text),
        do: {line, app}
  end

  defp findings(module, source),
    do: for({line, app} <- named_apps(source), do: "#{module}:#{line} names apps/#{app}")

  @tag scenario: "testing/FR-1136/S2"
  test "no shipped rule names a product's app" do
    found =
      for path <- Path.wildcard(Path.join(@rules, "*.ex")),
          source = File.read!(path),
          [_, module] <- [Regex.run(~r/defmodule ([\w.]+)/, source)],
          finding <- findings(module, source),
          do: finding

    assert Path.wildcard(Path.join(@rules, "*.ex")) != []
    assert found == []
  end

  test "a rule naming a product's app is named with its module and line" do
    source =
      ~s(defmodule Fixture.Rule do\n  @tests "apps/*/test/**"\n  @web "apps/shop_web/lib"\nend\n)

    assert findings("Fixture.Rule", source) == ["Fixture.Rule:3 names apps/shop_web"]
  end
end
