defmodule Lagrange.Loop.EntryEffortTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Loop.Config

  defp models(extra), do: Keyword.merge([coder: "opus", fallback: "sonnet"], extra)

  # coding-loop/FR-2184/S4
  @tag subject: "coding-loop/FR-2184/S4"
  test "an effort the model lacks is refused at load" do
    error =
      assert_raise ArgumentError, fn ->
        Config.validate(models: models(mechanical: [model: "haiku", effort: "xhigh"]))
      end

    assert Exception.message(error) =~ "mechanical"
    assert Exception.message(error) =~ ~s(["low", "medium", "high"])

    log =
      capture_log(fn ->
        config = Config.validate(models: models(coder: [model: "claude-opus-9", effort: "high"]))
        assert get_in(config, [:models, :coder, :contained, :model]) == "claude-opus-9"
      end)

    assert log =~ "claude-opus-9"
  end

  @tag subject: "Lagrange.Loop.Config/an-effort-the-model-accepts-loads"
  test "an effort the model accepts loads" do
    config = Config.validate(models: models(mechanical: [model: "haiku", effort: "high"]))
    assert get_in(config, [:models, :mechanical, :contained, :effort]) == "high"
  end
end
