defmodule Axonn.Promoted.NameTheModelEveryAgentRunsOn.LaunchNamesItsModelTest do
  @moduledoc """
  Promoted out of the archived change name-the-model-every-agent-runs-on.

  `{#model-access/FR-024/S1}` .. `{#model-access/FR-024/S4}` — every agent CLI
  launch names its model, its effort and its fallback, and none is left to the
  installed CLI's default.

  Graded on the argv `Args.invocation_args/2` composes, because the argv
  is the only place the CLI reads a choice from. The defaults are set here
  rather than read from `config/`, so the graders hold whatever the shipped
  environment names.
  """
  # Sync: swaps application env the whole node reads
  use ExUnit.Case, async: false

  alias Axonn.ModelAccess.Cli.Args
  alias Axonn.ModelAccess.Pins

  @default_model "claude-sonnet-5"
  @fallback "claude-haiku-4-5-20251001"

  setup do
    previous = Application.get_env(:axonn_model_access, Pins, [])
    on_exit(fn -> Application.put_env(:axonn_model_access, Pins, previous) end)

    Application.put_env(
      :axonn_model_access,
      Pins,
      Keyword.merge(previous, model: @default_model, effort: "medium", fallback_model: nil)
    )

    {:ok, previous: previous}
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/caller-that-names-nothing-still"
  test "a caller that names nothing still launches on a named model and effort" do
    args = Args.invocation_args("do it", [])

    assert flag(args, "--model") == @default_model
    assert flag(args, "--effort") == "medium"
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/caller-model-and-effort-win"
  test "the caller's model and effort win over the defaults" do
    args = Args.invocation_args("do it", model: "claude-opus-5", effort: "high")

    assert flag(args, "--model") == "claude-opus-5"
    assert flag(args, "--effort") == "high"
    assert Enum.count(args, &(&1 == "--model")) == 1
    assert Enum.count(args, &(&1 == "--effort")) == 1
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/alias-is-refused-before-anything"
  test "an alias is refused before anything launches", ctx do
    for alias_name <- ["opus", "sonnet", "haiku", "default"] do
      Application.put_env(
        :axonn_model_access,
        Pins,
        Keyword.put(ctx.previous, :model, alias_name)
      )

      error = assert_raise ArgumentError, fn -> Args.invocation_args("do it", []) end
      assert Exception.message(error) =~ alias_name
    end
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/configured-fallback-travels-with-every"
  test "a configured fallback travels with every launch", ctx do
    Application.put_env(
      :axonn_model_access,
      Pins,
      Keyword.merge(ctx.previous,
        model: "claude-opus-5",
        effort: "medium",
        fallback_model: @fallback
      )
    )

    for opts <- [[], [effort: "high"], [model: "claude-sonnet-5"]] do
      assert flag(Args.invocation_args("do it", opts), "--fallback-model") == @fallback
    end
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/no-fallback-is-named-when"
  test "no fallback is named when none is configured" do
    refute "--fallback-model" in Args.invocation_args("do it", [])
  end

  defp flag(args, name) do
    case Enum.find_index(args, &(&1 == name)) do
      nil -> flunk("#{name} is not in the argv: #{inspect(args)}")
      i -> Enum.at(args, i + 1)
    end
  end
end
