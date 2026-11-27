defmodule Mix.Tasks.LagrangeGen.MiseTomlTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  alias LagrangeGen.MiseToml

  @framework Path.expand("../../../../../mise.toml", __DIR__)

  defp pins(text) do
    for [_all, name, version] <- Regex.scan(~r/^"?([^"=\s\[]+)"?\s*=\s*"([^"]+)"$/m, text),
        into: %{},
        do: {name, version}
  end

  defp tools(text) do
    [_before, tools] = String.split(text, ~r/^\[tools\]$/m, parts: 2)
    tools |> String.split(~r/^\[/m) |> hd()
  end

  describe "a product installed with lagrange_gen.install" do
    @describetag scenario: "platform/FR-335/S1"

    test "pins every tool at the resolved Lagrange's pin and runs mise install before mix setup" do
      framework = @framework |> File.read!() |> tools() |> pins()

      for tool <- ["erlang", "elixir", "node", "aqua:jqlang/jq", "npm:@fission-ai/openspec"],
          do: assert(Map.has_key?(framework, tool), "the framework's mise.toml pins no #{tool}")

      test_project()
      |> Igniter.compose_task("lagrange_gen.install", [])
      |> assert_creates("mise.toml")
      |> tap(fn igniter ->
        text = igniter.rewrite |> Rewrite.source!("mise.toml") |> Rewrite.Source.get(:content)

        assert Map.take(pins(text), Map.keys(framework)) == framework
        assert text =~ ~s([tasks.setup]\nrun = ["mise install", "mix setup"]\n)
      end)
    end
  end

  describe "an upgrade" do
    @describetag scenario: "platform/FR-335/S2"

    test "moves the framework's pins and keeps the product's own tool" do
      product = """
      [tools]
      elixir = "1.20.4-otp-29"
      terraform = "1.9.0"

      [tasks.setup]
      run = ["mise install", "mix setup"]

      [env]
      FOO = "bar"
      """

      framework = """
      # The toolchain.
      [tools]
      erlang = "29.1.2"
      elixir = "1.21.0-otp-29"
      """

      text = MiseToml.merge(product, framework)

      assert pins(text) == %{
               "erlang" => "29.1.2",
               "elixir" => "1.21.0-otp-29",
               "terraform" => "1.9.0",
               "FOO" => "bar"
             }

      assert length(Regex.scan(~r/^\[tasks\.setup\]/m, text)) == 1
      assert MiseToml.merge(text, framework) == text
    end
  end
end
