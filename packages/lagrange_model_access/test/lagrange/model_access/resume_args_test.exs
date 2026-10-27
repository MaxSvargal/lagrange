defmodule Lagrange.ModelAccess.ResumeArgsTest do
  @moduledoc """
  Naming a session, resuming one, and refusing to do both (`agents/FR-091`).

  ## What this file is pinning

  A continuation is only worth having if the second launch reaches the same
  harness session. That is one flag, and the flag is the whole mechanism -- so
  the argv is asserted rather than the option being trusted to travel.

  The third test is the one that matters. `--session-id` names a session that
  must not exist yet and `--resume` names one that must; an invocation carrying
  both is a contradiction, and whichever way the CLI resolved it the caller did
  not decide. The refusal happens here, where the pair was composed, instead of
  at `execve` time where it reads as the harness failing to start.
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Args

  @session "01a0a021-1894-77ec-9835-b364edc65aa9"

  describe "the session flags" do
    @tag subject: "Lagrange.ModelAccess.Cli.Args/preset-session-id-becomes-session"
    test "🔒 a preset session id becomes --session-id" do
      args = Args.invocation_args("build it", session_id: @session)

      assert flag(args, "--session-id") == @session
      refute "--resume" in args
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/resumed-session-id-becomes-resume"
    test "🔒 a resumed session id becomes --resume" do
      args = Args.invocation_args("keep going", resume_session_id: @session)

      assert flag(args, "--resume") == @session
      refute "--session-id" in args
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/naming-new-session-resuming-one"
    test "🔒 naming a new session and resuming one at once is refused" do
      assert_raise ArgumentError, ~r/not both/, fn ->
        Args.invocation_args("keep going", session_id: @session, resume_session_id: @session)
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/invocation-names-neither-carries-neither"
    test "🔒 an invocation that names neither carries neither flag" do
      args = Args.invocation_args("build it")

      refute "--session-id" in args
      refute "--resume" in args
    end
  end

  defp flag(args, name) do
    Enum.at(args, Enum.find_index(args, &(&1 == name)) + 1)
  end
end
