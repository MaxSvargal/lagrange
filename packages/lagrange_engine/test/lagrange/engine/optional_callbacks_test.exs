defmodule Lagrange.Engine.OptionalCallbacksTest do
  @moduledoc "The optional `Check` and `Tool` callbacks are called through their behaviours."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Check
  alias Lagrange.Engine.Tool

  defmodule Full do
    @behaviour Lagrange.Engine.Check
    def judge(_artifact, _context), do: {:passed, %{}}
    def carried(_verdict), do: %{"sentinel" => "carried"}
    def recorded(_verdict), do: [{:sentinel, %{}}]
    def failures(_verdict), do: [:sentinel]
    def escalation(_carried, _before), do: %{"at" => "sentinel"}
  end

  defmodule Bare do
    @behaviour Lagrange.Engine.Check
    def judge(_artifact, _context), do: {:passed, %{}}
  end

  defmodule Estimating do
    def estimate(_inputs, _context), do: {:ok, %{sentinel: true}}
  end

  @tag subject: "Lagrange.Engine.Check/defined-callbacks-answer"
  test "a check that defines the callbacks answers its own" do
    verdict = {:failed, :why}
    assert Check.carried(Full, verdict) == %{"sentinel" => "carried"}
    assert Check.recorded(Full, verdict) == [{:sentinel, %{}}]
    assert Check.failures(Full, verdict) == [:sentinel]
    assert Check.escalation(Full, %{}, %{}) == %{"at" => "sentinel"}
  end

  @tag subject: "Lagrange.Engine.Check/missing-callbacks-default"
  test "a check that defines only judge/2 answers the defaults" do
    assert Check.carried(Bare, {:failed, :why}) == %{"verdict" => "failed", "report" => "why"}
    assert Check.recorded(Bare, {:failed, :why}) == []
    assert Check.failures(Bare, {:failed, :why}) == [:why]
    assert Check.escalation(Bare, %{}, %{}) == nil
  end

  @tag subject: "Lagrange.Engine.Tool.estimate/3"
  test "a tool answers its estimate or :unknown" do
    assert Tool.estimate(Estimating, %{}, %{}) == {:ok, %{sentinel: true}}
    assert Tool.estimate(Bare, %{}, %{}) == :unknown
  end
end
