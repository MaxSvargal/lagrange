defmodule Lagrange.ModelAccess.UnpricedPriceCheckTest do
  @moduledoc "The boot check on the price for unpriced models (`model-access/FR-071`)."
  # Sync: app_env -- the doctor reads the node's application env.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Application, as: Platform

  @variable "OPENAI_COMPATIBLE_USD_PER_MTOK"

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })
  end

  defp lines, do: Enum.map(Platform.diagnose(), &Platform.line/1)

  @tag scenario: "model-access/FR-071/S1"
  test "a malformed value warns naming the variable and the shape, and the release boots" do
    LagrangeTestKit.Env.with_env(%{@variable => "0,5;1,5"})

    assert [line] = Enum.filter(lines(), &(&1 =~ @variable))
    assert line =~ ~r/^warn /
    assert line =~ "<input>,<output>"
    assert line =~ "estimated"

    assert ExUnit.CaptureLog.capture_log(fn -> assert :ok = Platform.check_boot!() end) =~
             @variable
  end

  @tag subject: "model-access/FR-071/S1/value-cut-at-40"
  test "a long malformed value is shown no further than its first 40 characters" do
    LagrangeTestKit.Env.with_env(%{@variable => String.duplicate("x", 40) <> "SECRET"})

    assert [line] = Enum.filter(lines(), &(&1 =~ @variable))
    refute line =~ "SECRET"
  end

  @tag scenario: "model-access/FR-071/S2"
  test "an unset variable names nothing" do
    LagrangeTestKit.Env.with_env(%{@variable => nil})

    assert Lagrange.ModelAccess.Config.unpriced_price() == :unset
    refute Enum.any?(lines(), &(&1 =~ @variable))
  end

  @tag subject: "model-access/FR-071/S2/well-formed"
  test "a well-formed value names nothing" do
    LagrangeTestKit.Env.with_env(%{@variable => "0.5,1.5"})

    refute Enum.any?(lines(), &(&1 =~ @variable))
  end
end
