defmodule Axonn.ModelAccess.SystemPromptArgsTest do
  @moduledoc """
  The system prompt a launch is composed with: the stable layers first, then
  a boundary note that names no path (`agents/FR-279`).

  Before this, the note carried the run's own scratch path, so no two runs
  shared a system prompt and the provider cached none of it.
  """
  use ExUnit.Case, async: true

  alias Axonn.Engine.Prompt.Boundary
  alias Axonn.ModelAccess.Cli.Args
  alias Axonn.ModelAccess.Cli.Env

  @flag "--append-system-prompt"

  defp statement(args) do
    case Enum.find_index(args, &(&1 == @flag)) do
      nil -> nil
      index -> Enum.at(args, index + 1)
    end
  end

  defp home, do: Path.join(System.tmp_dir!(), "fr279-#{System.unique_integer([:positive])}")

  @tag subject: "Axonn.ModelAccess.Cli.Args/boundary-note-holds-path-run"
  test "🔒 the boundary note holds no path of the run's, and is the same for every run" do
    first = home()
    second = home()

    note = statement(Args.pinned_config_args(home: first))

    refute note =~ first

    refute note =~
             Env.pinned_env(home: first, toolchain: nil) |> List.keyfind("TMPDIR", 0) |> elem(1)

    assert note == statement(Args.pinned_config_args(home: second))
    assert note == Boundary.statement()
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/names-variable-child-env-pins"
  test "it names the variable the child's env pins, so it still says where" do
    assert statement(Args.pinned_config_args(home: home())) =~ "`$TMPDIR`"
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/system-layers-lead-boundary-note"
  test "🔒 the system layers lead, the boundary note closes" do
    args = Args.pinned_config_args(home: home(), system: ["preamble", "You are the Coder."])

    assert statement(args) == "preamble\n\nYou are the Coder.\n\n" <> Boundary.statement()
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/system-layers-without-home-sent"
  test "system layers without a home are sent alone, and nothing without either" do
    assert statement(Args.pinned_config_args(system: ["preamble"])) == "preamble"
    assert statement(Args.pinned_config_args([])) == nil
  end
end
