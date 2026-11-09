defmodule Lagrange.ModelAccess.TheAdapterOwnsNoPlatformTextTest do
  @moduledoc """
  `model-access/FR-021/S4`: the model pins and the confinement note live
  outside the delegated-CLI adapter, the adapter reads them like any other
  caller, and a launch's argv and system prompt are what they were.
  Promoted out of `keep-platform-text-out-of-the-cli-adapter`.
  """

  use ExUnit.Case, async: true

  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Pins

  @locked "Your writable scratch directory is the one `$TMPDIR` names. Write " <>
            "temporary files there, not to /tmp or any other absolute path. " <>
            "This run is confined: a path outside your working directory and " <>
            "that scratch directory is refused by the operating system, and " <>
            "retrying it or moving it elsewhere will be refused the same way."

  @tag subject: "model-access/FR-021/S4"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the confinement note is the locked text, and a confined launch ends with it", %{
    tmp_dir: tmp_dir
  } do
    assert Boundary.statement() == @locked

    args = Args.pinned_config_args(home: tmp_dir, system: ["preamble"])
    [_flag, prompt] = Enum.drop_while(args, &(&1 != "--append-system-prompt")) |> Enum.take(2)

    assert prompt == "preamble\n\n" <> @locked
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/unconfined-launch-carries-no-note"
  test "an unconfined launch carries no note" do
    refute "--append-system-prompt" in Args.pinned_config_args([])
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/launch-names-exactly-pins-model"
  test "the launch names exactly the pins model-access resolves" do
    opts = [model: "claude-sonnet-5-5", effort: "high", fallback_model: "claude-sonnet-5"]
    argv = Args.invocation_args("p", opts)

    assert Pins.selection(opts) == %{
             model: "claude-sonnet-5-5",
             effort: "high",
             fallback_model: "claude-sonnet-5"
           }

    assert flag(argv, "--model") == "claude-sonnet-5-5"
    assert flag(argv, "--effort") == "high"
    assert flag(argv, "--fallback-model") == "claude-sonnet-5"
  end

  @tag subject: "Lagrange.ModelAccess.Pins/fallback-equal-to-model-is"
  test "a fallback equal to the model is dropped, and an alias is refused" do
    assert %{fallback_model: nil} =
             Pins.selection(model: "claude-sonnet-5", fallback_model: "claude-sonnet-5")

    assert_raise ArgumentError, ~r/not a pinned model id/, fn -> Pins.selection(model: "opus") end
    assert_raise ArgumentError, fn -> Args.invocation_args("p", model: "opus") end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/configured-pins-are-ones-launch"
  test "the configured pins are the ones a launch without overrides names" do
    argv = Args.invocation_args("p", [])
    assert flag(argv, "--model") == Pins.configured(:model)
  end

  defp flag(argv, name) do
    case Enum.drop_while(argv, &(&1 != name)) do
      [^name, value | _] -> value
      [] -> nil
    end
  end
end
