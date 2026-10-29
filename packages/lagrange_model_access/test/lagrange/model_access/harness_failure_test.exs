defmodule Lagrange.ModelAccess.HarnessFailureTest do
  @moduledoc """
  A harness failure names itself (agents spec "A harness failure names itself").

  ## The five runs this was written against

  Eight runs failed on 2026-08-23. Three are the dispatch defect. The other
  five failed for reasons the platform had all the evidence for and said none
  of:

    * two died on `EPERM: operation not permitted, open '/tmp/claude-501'`,
      reported as `:no_terminal_event` with a byte count -- the path was in the
      tail the whole time;
    * two reported `%Jason.DecodeError{position: 0, token: nil, data: "Not
      logged in · Please run /login"}`, an authentication failure wearing a
      parser's clothes, which sent the reader to look for malformed output;
    * one reported `exit_status: 137` with an empty tail, which is SIGKILL with
      the arithmetic left to the reader.

  ## Why these are pure-function tests

  `test_helper.exs` excludes `:integration_cli`, so anything needing the real
  binary would not run in the suite that gates merges -- and the classification
  needs nothing from it. It is a function over an exit status and the child's
  own output, both of which the driver already collects, so every case below is
  the recorded material fed straight in. `Axonn.Engine.Roles.Model.Delegated.CliTest`
  is where the same names are asserted coming out of a real port.
  """
  use ExUnit.Case, async: true

  describe "🔒 an unauthenticated harness says so (D4)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/recorded-message-named-authentication-failure"
    test "the recorded message is named as an authentication failure" do
      assert {:not_authenticated, detail} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(
                 1,
                 "Not logged in · Please run /login"
               )

      # ⚠️ Operator-facing text, not only an atom. The whole value of this name
      # over `:no_terminal_event` is that it tells the one person who can fix
      # it what to do, in the thirty seconds it takes.
      assert detail.remedy =~ "not authenticated"
      assert detail.remedy =~ "login" or detail.remedy =~ "credential"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/run-model-merely-wrote-about"
    test "a run whose model merely wrote about logging in is NOT named" do
      # ⚠️ The false positive that would matter, and the reason the markers are
      # the harness's own phrases rather than a word like "auth". This text is
      # a plausible answer for a login screen, on a run that succeeded.
      assert :unnamed =
               Lagrange.ModelAccess.Cli.Events.harness_failure(
                 0,
                 ~s({"summary":"a sign-in form with an auth error state"})
               )
    end
  end

  describe "🔒 a killed child reports the signal (D4)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/137-sigkill-name-says-arithmetic"
    test "137 is SIGKILL by name, and says the arithmetic rather than assuming it" do
      assert {:killed_by_signal, detail} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(137, "")

      assert detail.signal == 9
      assert detail.signal_name == "SIGKILL"

      # ⚠️ 128 + 9 spelled out. The measured report was `exit_status: 137` and
      # nothing else, which asks the reader to know the shell's convention --
      # and a reader who does not know it reads 137 as an application's own
      # exit code.
      assert detail.remedy =~ "128 + 9"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/sigterm-platform-cancellation-named-too"
    test "SIGTERM -- this platform's own cancellation -- is named too" do
      assert {:killed_by_signal, %{signal: 15, signal_name: "SIGTERM"}} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(143, "")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/signal-name-table-reports-number"
    test "a signal with no name in the table reports its number, never a guess" do
      assert {:killed_by_signal, %{signal: 31, signal_name: "signal 31"}} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(159, "")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/ordinary-non-zero-exit-signal"
    test "an ordinary non-zero exit is not a signal" do
      assert :unnamed = Lagrange.ModelAccess.Cli.Events.harness_failure(1, "")
      assert :unnamed = Lagrange.ModelAccess.Cli.Events.harness_failure(0, "")
      assert :unnamed = Lagrange.ModelAccess.Cli.Events.harness_failure(128, "")
    end
  end

  describe "🔒 a confinement denial names the path (D4)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/recorded-eperm-tail-yields-denial"
    test "the recorded EPERM tail yields the denial, the operation and the path" do
      assert {:confinement_denied, detail} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(
                 1,
                 "EPERM: operation not permitted, open '/tmp/claude-501'"
               )

      assert detail.denied_path == "/tmp/claude-501"
      assert detail.denied_operation == "open"

      # ⚠️ Naming the denial is not permission to widen the confinement.
      # `openspec/config.yaml` puts sandbox boundaries at `critical` blast
      # radius, so this text says so where the reader of the failure is.
      assert detail.remedy =~ "not permission to widen"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/denial-path-attached-still-denial"
    test "a denial with no path attached is still a denial" do
      assert {:confinement_denied, %{denied_path: nil}} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(
                 1,
                 "EPERM: operation not permitted"
               )
    end
  end

  # ⚠️ `model-access/FR-017`/S2, the exit 7 case, is asserted in
  # `Lagrange.ModelAccess.InvocationSize.AnArgumentListFailureIsNamedTest`, not here.

  describe "🔒 :no_terminal_event stays the residue, not the catch-all" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/failure-none-three-explains-left"
    test "a failure none of the three explains is left unnamed" do
      # ⚠️ The assertion that keeps the other three honest. A classifier that
      # named everything would leave no member meaning "the harness produced no
      # terminal line and we cannot say why" -- which is a real state, and the
      # honest report of it.
      assert :unnamed =
               Lagrange.ModelAccess.Cli.Events.harness_failure(2, "usage: claude [options]")

      assert :unnamed = Lagrange.ModelAccess.Cli.Events.harness_failure(nil, nil)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/words-beat-arithmetic-denied-child"
    test "🔒 words beat arithmetic when a denied child is then killed" do
      # ⚠️ Both signals are present: the denial in the words, SIGKILL in the
      # status. The denial is the CAUSE and the signal is how it ended, so
      # naming the signal here would send the reader looking for a memory limit
      # and away from the confinement rule that actually stopped the run.
      assert {:confinement_denied, %{denied_path: "/tmp/claude-501"}} =
               Lagrange.ModelAccess.Cli.Events.harness_failure(
                 137,
                 "EPERM: operation not permitted, open '/tmp/claude-501'"
               )
    end
  end
end
