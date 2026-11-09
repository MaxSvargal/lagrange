defmodule Lagrange.ModelAccess.DelegatedDeadlineTest do
  @moduledoc """
  The no-output deadline, the FR-014 write path, and the credential channel.

  ## Why the deadline needs more than a clock

  `FR-012` says terminate a backend that produces no output within a stated
  deadline. The obvious implementation is a timer, and it is wrong in a way that
  only shows up under load.

  MEASURED on the real launch path (a child writing 200812 bytes):

      ack omitted  -> exactly 10240 bytes arrive, then silence forever
      ack sent     -> all 200812 bytes arrive, exit status 0

  10240 is `DEFAULT_STDIO_WINDOW` (`muontrap.c:102`). `child_wait_loop()` only
  polls the output fds while `stdio_bytes_avail > 0` (`muontrap.c:850,856`) and
  `process_acks()` is the only thing that restores credit (`muontrap.c:742`).

  So a stalled reader in *this* module and an unresponsive harness produce the
  identical observable, and a clock-only deadline resolves it in the worse
  direction: it records `:unresponsive` -> `:timeout`, blaming the harness for
  our bug. These tests pin the distinction.
  """
  use ExUnit.Case, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.Cli.Env

  describe "🔒 the stall this deadline must not misreport is real (T047)" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.ModelAccess.Cli.Events/omitting-ack-stops-output-exactly"
    test "omitting the ack stops output at exactly the window, with no error", ctx do
      # ⚠️ Asserts a property of the DEPENDENCY, deliberately: it is the premise
      # `no_output_deadline/3`'s second branch exists for. If muontrap ever
      # stops gating the poll on available credit, this fails and the
      # `:reader_stalled` branch can be reconsidered rather than left as
      # unreachable code that still looks load-bearing.
      script = "for i in $(seq 1 400); do printf '%0500dX\\n' $i; done"
      opts = Launch.port_options("/bin/sh", ["-c", script], with_storage([], ctx))
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      received = drain_without_ack(port, 0)
      Launch.terminate(port)

      assert received == Lagrange.ModelAccess.Cli.Events.stdio_window_bytes(), """
      Expected output to stop at exactly the stdio window (#{Lagrange.ModelAccess.Cli.Events.stdio_window_bytes()}
      bytes) when the ack is omitted; got #{received}.

      If this is now larger, muontrap no longer gates polling on available
      credit and a missing ack is no longer silent -- re-measure before
      trusting the :reader_stalled branch.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/same-child-completes-ack-sent"
    test "the same child completes when the ack IS sent", ctx do
      # The control. Without it the test above proves only that output stopped,
      # not that the ack is what would have kept it going -- a child that simply
      # wrote 10240 bytes and exited would satisfy it just as well.
      script = "for i in $(seq 1 400); do printf '%0500dX\\n' $i; done"
      opts = Launch.port_options("/bin/sh", ["-c", script], with_storage([], ctx))
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      {status, received} = drain_with_ack(port, 0)

      assert status == :exited

      assert received > Lagrange.ModelAccess.Cli.Events.stdio_window_bytes() * 10,
             "acking must let the child past the window; got only #{received} bytes"
    end
  end

  describe "the no-output deadline (T047, FR-012)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/before-deadline-elapses-run-still"
    test "before the deadline elapses the run is still running" do
      assert Lagrange.ModelAccess.Cli.Events.no_output_deadline(999, 0, deadline_ms: 1_000) ==
               :running
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/quiet-harness-expires-unresponsive"
    test "a quiet harness expires as :unresponsive" do
      assert Lagrange.ModelAccess.Cli.Events.no_output_deadline(1_000, 0, deadline_ms: 1_000) ==
               {:expired, :unresponsive}
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/full-unacknowledged-window-expires-reader"
    test "🔒 a full unacknowledged window expires as :reader_stalled, not :unresponsive" do
      # THE test for T047. A clock-only implementation returns :unresponsive
      # here, and it is wrong: the harness was never given the chance to speak.
      window = Lagrange.ModelAccess.Cli.Events.stdio_window_bytes()

      assert Lagrange.ModelAccess.Cli.Events.no_output_deadline(1_000, window, deadline_ms: 1_000) ==
               {:expired, :reader_stalled},
             """
             A deadline that expired while this module held the wrapper's ENTIRE
             flow-control window unacknowledged is a defect here, not an unresponsive
             harness -- the wrapper stopped polling because we never acked
             (muontrap.c:850,856).

             Recording it as :unresponsive sends an operator to investigate a harness
             that was working correctly, and hides a platform bug behind a plausible
             outcome. That is the indistinguishability FR-012 and FR-014 forbid,
             reached from the other side.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/unacknowledged-count-below-window-still"
    test "🔒 an unacknowledged count below the window is still the harness's silence" do
      # The other direction, and it matters just as much: below the window the
      # wrapper still has credit and is still polling, so a silence there IS the
      # harness's. Calling it a reader stall would over-claim a bug in this
      # module -- the same over-claiming defect, with the sign flipped.
      below = Lagrange.ModelAccess.Cli.Events.stdio_window_bytes() - 1

      assert Lagrange.ModelAccess.Cli.Events.no_output_deadline(1_000, below, deadline_ms: 1_000) ==
               {:expired, :unresponsive},
             "below the window the wrapper still has credit; the silence is the harness's"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/deadline-stated-configurable-rather-implied"
    test "the deadline is stated and configurable rather than implied" do
      # FR-012 requires the deadline to EXIST and be STATED; spec.md defers the
      # value to operational configuration.
      assert is_integer(Lagrange.ModelAccess.Cli.Events.no_output_deadline_ms())
      assert Lagrange.ModelAccess.Cli.Events.no_output_deadline_ms() > 0
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/both-expiries-terminate-unresponsive-fr"
    test "both expiries terminate as unresponsive (FR-013)" do
      for reason <- [:unresponsive, :reader_stalled] do
        assert Lagrange.ModelAccess.Cli.Events.expiry_outcome({:expired, reason}) == :unresponsive
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/two-expiries-distinguishable-operator"
    test "🔒 the two expiries are distinguishable to an operator" do
      # They collapse onto ONE member of the closed set by necessity, so the
      # atom cannot carry the difference and the detail must.
      unresponsive = Lagrange.ModelAccess.Cli.Events.expiry_detail({:expired, :unresponsive})
      stalled = Lagrange.ModelAccess.Cli.Events.expiry_detail({:expired, :reader_stalled})

      assert unresponsive != stalled, """
      Both expiries map to :unresponsive -> :timeout, so the detail string is
      the ONLY thing distinguishing "investigate the harness" from "this
      platform has a bug". Identical details make FR-013's distinguishability
      requirement unsatisfiable for this outcome.
      """

      assert stalled =~ "unacknowledged"
    end
  end

  describe "the FR-014 declaration (T050)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/unmet-guarantee-carries-level-note"
    test "each unmet guarantee carries its level and note" do
      gaps = Launch.unmet_guarantees()

      assert gaps != []

      for {name, entry} <- gaps do
        assert is_atom(name)
        assert %{level: level, note: note} = entry
        assert level in [:self_reported, :not_provided]
        assert is_binary(note) and note != ""
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/self-reported-preserved-rather-flattened"
    test "🔒 self-reported is preserved rather than flattened into missing" do
      gaps = Map.new(Launch.unmet_guarantees())

      assert %{level: :self_reported} = gaps[:consumption_measurement], """
      Consumption WAS reported -- by the harness, about itself. Flattening it to
      "missing" under-reports a figure the platform holds; recording it as
      provided claims the platform observed it. FR-027 turns on exactly that
      difference, and only the three-valued level carries it.
      """

      assert %{level: :not_provided} = gaps[:per_call_tracing]
    end
  end

  describe "the credential channel (T051, FR-005, metering/FR-003)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/parent-session-scrubbed-launch-request"
    test "🔒 the parent session is scrubbed from every launch, not on request", ctx do
      # MEASURED: with no :env at all the child inherits CLAUDECODE from this
      # VM and the CLI refuses to launch. So the scrub belongs at the single
      # launch point rather than at each call site.
      opts = Launch.port_options("/bin/echo", ["hi"], with_storage([], ctx))
      env = Keyword.fetch!(opts, :env)

      for var <- Env.scrubbed_env_vars() do
        assert {String.to_charlist(var), false} in env,
               "#{var} must be unset on every invocation, including one that passed no :env"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/caller-re-introduce-parent-session"
    test "🔒 a caller cannot re-introduce the parent session as a credential" do
      # The scrub is appended last precisely so this cannot happen. muontrap
      # takes the LAST value for a duplicated key, so ordering is the mechanism.
      env = Env.invocation_env([{"CLAUDECODE", "1"}])

      refute {"CLAUDECODE", "1"} in env, """
      A caller passing CLAUDECODE as a credential must not defeat the scrub --
      accidentally or otherwise. Every invocation would then fail the nesting
      guard, and the failure would look like the CLI being broken.
      """

      assert {"CLAUDECODE", nil} in env
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/credentials-carried-per-invocation"
    test "credentials are carried per invocation" do
      env = Env.invocation_env([{"CLAUDE_CODE_OAUTH_TOKEN", "sk-probe"}])

      assert {"CLAUDE_CODE_OAUTH_TOKEN", "sk-probe"} in env
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/api-key-never-reaches-delegated"
    test "🔒 an API key never reaches the delegated CLI's env" do
      # `@forbidden_env_fragments` (hardening/linux.ex) rejects API_KEY in a
      # sandbox; the CLI child holds no API key either: one runs on `:api`.
      env = Env.invocation_env([{"ANTHROPIC_API_KEY", "sk-probe"}])

      refute Enum.any?(env, &match?({"ANTHROPIC_API_KEY", value} when is_binary(value), &1))
    end
  end

  describe "funding source from system/init (T051, metering/FR-003)" do
    # Captured verbatim from claude v2.1.41.
    @init_with_key %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => "ANTHROPIC_API_KEY",
      "session_id" => "s-1"
    }
    @init_none %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => "none",
      "session_id" => "s-2"
    }

    @tag subject: "Lagrange.ModelAccess.Cli.Events/injected-key-attributed-whoever-supplied"
    test "an injected key is attributed to whoever supplied it" do
      assert Lagrange.ModelAccess.Cli.Events.funding_source(@init_with_key, :tenant) ==
               :tenant

      assert Lagrange.ModelAccess.Cli.Events.funding_source(@init_with_key, :platform) ==
               :platform
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/none-platform-oauth-token-injected"
    test "🔒 \"none\" with the platform's OAuth token injected is that token's spend" do
      # The CLI reports `"none"` for an OAuth token as it does for no
      # credential; only what the launch carried tells them apart.
      events = Lagrange.ModelAccess.Cli.Events
      oauth = Lagrange.ModelAccess.Cli.Env.oauth_token_env_name()

      assert events.funding_source(@init_none, :platform, [oauth]) == :platform
      assert events.funding_source(@init_none, :tenant, [oauth]) == :tenant
      assert events.funding_source(@init_none, :platform, ["ANTHROPIC_API_KEY"]) == :unfunded
      assert events.funding_source(@init_none, :platform, []) == :unfunded
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/none-means-key-used-neither"
    test "🔒 \"none\" means no key was used, and it is neither of the other two" do
      # With no key injected, v2.1.41 reports apiKeySource as the string
      # "none": present and non-nil, meaning no API key was used at all.
      #
      # Two plausible implementations both get this wrong: "non-nil means we
      # funded it" records a platform-funded run, and "unrecognised means the
      # harness had its own" records a harness-supplied one. Both attribute
      # spend to someone who did not pay it.
      #
      # The atom is `:unfunded`, the reading of what the harness reported.
      # `Axonn.Metering.DelegatedMeteringTest` asserts the recorded funding of
      # a subscription run, which this test cannot.
      assert Lagrange.ModelAccess.Cli.Events.funding_source(@init_none, :platform) ==
               :unfunded,
             """
             apiKeySource "none" means this host authenticated by subscription rather
             than by a key this platform supplied. Recording it as platform-funded
             bills a run against a credential that was never used.
             """

      assert Lagrange.ModelAccess.Cli.Events.funding_source(@init_none, :tenant) == :unfunded,
             "a run that used no key used no key regardless of who WOULD have supplied one"

      # ⚠️ Reading `"none"` correctly is worth nothing if the reading has
      # nowhere to go: the ledger has to hold a funding source for it.
      assert Lagrange.Metering.ConsumptionRecord
             |> Ash.Resource.Info.attribute(:funding_source)
             |> then(& &1.constraints[:one_of])
             |> Enum.member?(:subscription_supplied),
             """
             `:unfunded` has no honest representation in the consumption ledger
             again, so a subscription-funded run writes no row and its quota is
             recorded as nothing consumed. That is D14b, and D21 answered it by
             widening the column rather than by mapping onto a wrong member.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/credential-harness-held-itself-attributed"
    test "a credential the harness held itself is not attributed to a tenant" do
      event = %{@init_none | "apiKeySource" => "apiKeyHelper"}

      assert Lagrange.ModelAccess.Cli.Events.funding_source(event, :tenant) ==
               :harness_supplied,
             "billing a tenant for a credential they never gave us is metering/FR-003's failure"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/absent-field-unknown-never-default"
    test "🔒 an absent field is unknown, never a default" do
      event = Map.delete(@init_none, "apiKeySource")

      assert Lagrange.ModelAccess.Cli.Events.funding_source(event, :platform) == :unknown,
             """
             FR-032's rule: a value the backend cannot report is recorded as unknown,
             never as a default or a configured value. A guessed funding source is
             indistinguishable from an observed one.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/non-init-event-carries-funding"
    test "a non-init event carries no funding source" do
      assert Lagrange.ModelAccess.Cli.Events.funding_source(%{"type" => "result"}, :platform) ==
               :unknown
    end
  end

  defp drain_without_ack(port, acc) do
    receive do
      {^port, {:data, data}} -> drain_without_ack(port, acc + byte_size(data))
      {^port, {:exit_status, _}} -> acc
    after
      2_000 -> acc
    end
  end

  defp drain_with_ack(port, acc) do
    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        drain_with_ack(port, acc + byte_size(data))

      {^port, {:exit_status, _}} ->
        {:exited, acc}
    after
      5_000 -> {:stalled, acc}
    end
  end
end
