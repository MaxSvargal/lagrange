defmodule Axonn.ModelAccess.CredentialLeakTest do
  @moduledoc """
  A sentinel credential value appears in **no** metering record, telemetry
  export, or sandbox-reachable state, proven by searching each for that exact
  string.

  ## Why a sentinel, and not an assertion about redaction

  `SC-008` names the oracle deliberately: *"verified by searching each for a
  sentinel credential value"*. The distinction is the whole point of this file.

  A test that asserts `redact/1` returned `"[FILTERED]"` is satisfied by a
  redaction function agreeing with its own tests -- it proves the function was
  called on the value the test handed it, never that the value is absent from
  the places it actually travels to. Searching a **rendered surface** for a
  string the redactor has never seen cannot be satisfied that way. It fails if
  a new field carries the secret, if a format change bypasses the redactor, or
  if the redactor is removed and its unit tests deleted alongside it.

  This is the observe-the-outcome rule applied to a secret, not to a sandbox:
  observe the absence, do not confirm the mechanism was invoked.

  ## ⚠️ The sentinel must never be a fixed literal

  It is generated per-run from `:crypto.strong_rand_bytes/1`. A hardcoded
  sentinel would eventually be committed into a fixture, an expected-output
  file, or a snapshot -- and from then on every search would find it in the
  repository rather than in the surface under test, which inverts the result
  silently.

  ## What is searched, and what is NOT -- stated because the task names four

  T054 and `SC-008` name four surfaces: run history, telemetry exports,
  metering records, and sandbox-reachable state; `FR-005` names **logs** as a
  fifth. Four exist. This file searches those four and says so:

      metering records          searched -- ConsumptionRecord + AccountingGap,
                                every column, read back through Ash
      telemetry export          no delegated metering event is emitted any
                                more; its replacement surface, the queued
                                `MeteringWriter` job's arguments, is searched
                                with the sentinel planted in the harness's
                                own events
      logs                      searched -- `FR-005` names logs too, and both
                                of the ledger's gap branches inspect the
                                attribution verbatim
      sandbox-reachable state   searched -- HALF here (the delegated CLI's own
                                child environment); the composed launch argv is
                                searched in `ex_sandbox`, see below
      run history               ⚠️ DOES NOT EXIST YET

  ⚠️ The composed-argv half of the sandbox surface lives in the `ex_sandbox`
  library's own hardening suite. It started here
  and moved because `library_boundary_test.exs` caught the reference:
  that library's Linux hardening module is private (it is not on the public
  list in `contracts/boundary.md`). The tests moved; the
  public list did not grow.

  Run history has no implementation in this umbrella -- no module holds it,
  and live fan-out (`Axonn.Engine.Events`) keeps no log. CHECKED, not assumed.

  Writing a fourth search against a store that does not exist would produce a
  passing assertion over an empty collection, which is the strongest-looking
  and least informative outcome available. `test_run_history_is_not_yet_a_
  surface/1` below asserts the **absence of the module** instead, so this file
  fails loudly when `007` lands and forces the search to be written then. Not
  demonstrated is a third outcome, not a pass.

  ## ⚠️ WAS / LOST / NOW: what the metering searches used to cross

  WAS: every search here drove `ReqLLM.Telemetry.stop_request/3` with an
  `Axonn.Metering.Attribution`-packed option list -- the `:direct_api`
  backend's path. On that path the platform **resolved the tenant's registered
  credential before the call**, so the sentinel
  written into `ModelAccess.Credential` was on a route that genuinely reached
  the attribution channel, the telemetry event and the rows. Routing it one
  field further was a one-line mutation, and the moduledoc below records that
  such a mutation was planted and caught.

  LOST: the `:direct_api` backend is removed ("LLM call by API is banned"), and
  with it `Attribution`, `UsageUnits` and the `req_llm` events. **Nothing on
  the metering path reads a tenant's stored credential any more** -- the
  harness authenticates itself and reports `apiKeySource` afterwards. So
  "register a credential, meter a call, search the rows" no longer crosses a
  route the secret could take, and on its own it would be a search over a
  surface with no path to the needle.

  ⚠️ And then the table itself went: `model-access/FR-004`–`FR-006` and
  `015-FR-024` are withdrawn with `Axonn.ModelAccess.Credential`, so the
  registration each search below used to open with is not merely weak, it has
  nowhere to write. The searches keep the halves that cross a real route.

  NOW: the searches are driven through the **delegated** path
  (`Axonn.ModelAccess.Consumption.record_delegated/3` -> `MeteringWriter` -> rows), and the
  sentinel is planted where a secret can plausibly travel on THAT path:

    * in the harness's own terminal event, which the platform receives whole.
      `Axonn.ModelAccess.Consumption.record_delegated/3` projects four counters, a cost, a
      model name and an identity out of that event and stores nothing else --
      so the row search is non-vacuous again, and a ledger that stored the raw
      event fails it.
    * on the attribution channel, which both of the ledger's gap branches
      inspect verbatim into a `Logger.warning`.

  ⚠️ WAS: one thing this file deliberately did NOT assert, because it was
  FALSE. The model call put the harness's `result` and `init` maps onto a
  telemetry event **whole**, so a credential the harness echoed into its own
  transcript -- and MEASURED, a 401's provider error text arrives as the
  assistant's answer (see `refusal_classification_test.exs`) -- reached every
  exporter attached to that event. NOW (launch-the-claude-cli-from-model-access):
  that event is gone. The model call hands its events to the ledger directly,
  and the queued job is what crosses a process boundary -- so the search that
  replaces the telemetry one plants the sentinel in the events themselves.
  """
  use Axonn.Platform.DataCase, async: true
  # guards: unstated -- no credential appears in a run's stored history
  # guards: unstated -- a credential leak is judged by visible behaviour, never by mechanism

  require Ash.Query

  alias Axonn.Metering
  alias Axonn.ModelAccess.Cli.Env
  alias Axonn.TestSupport.Generators

  # ⚠️ Random per run, never a literal. See the moduledoc.
  defp sentinel do
    "sk-ant-sentinel-" <> Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)
  end

  setup do
    admin = Generators.Accounts.platform_admin()

    %{
      admin: admin,
      secret: sentinel(),
      tenant: "tenant-#{System.unique_integer([:positive])}"
    }
  end

  describe "🔒 the sentinel is absent from metering records (SC-008)" do
    test "no column of any row written by a metered run carries it", %{
      admin: admin,
      secret: secret,
      tenant: tenant
    } do
      run_ref = meter(tenant)

      # Read the rows back through Ash and render EVERY field, rather than
      # asserting on the columns this test happens to know about. A secret that
      # reached a column added after this test was written would otherwise go
      # unseen -- and a new column is exactly how this regresses.
      rendered = render(records_for(run_ref, admin)) <> render(gaps_for(tenant, admin))

      refute rendered =~ secret, """
      the sentinel credential appears in a metering record (FR-005, SC-008).

      `FR-005` forbids recording a model credential in metering records. This
      search is over every field of every row the run produced, so the leak is
      in one of them -- find it by inspecting the rendered rows rather than by
      narrowing this assertion.
      """
    end

    test "a secret the HARNESS itself echoed does not reach a row", %{
      admin: admin,
      secret: secret,
      tenant: tenant
    } do
      # The half that replaces what the direct path used to give this file: a
      # route the secret is genuinely on.
      #
      # The platform receives the harness's `system`/`init` and `result` maps
      # WHOLE and hands them to `Axonn.ModelAccess.Consumption.record_delegated/3`. MEASURED elsewhere
      # in this feature, a 401's provider error text arrives as the assistant's
      # own answer (`refusal_classification_test.exs`), so a credential echoed
      # into that text is not hypothetical. What keeps it out of the ledger is
      # that `Axonn.ModelAccess.Consumption.record_delegated/3` PROJECTS -- four counters, a cost, a model
      # name, an identity -- rather than storing what it was handed.
      #
      # ⚠️ So this fails the moment a column is added that carries the event,
      # which is precisely how the old version of this search regressed.
      events = [
        init_event(%{"apiKeyHelperText" => "using #{secret}"}),
        result_event(%{"result" => "Failed to authenticate with #{secret}"})
      ]

      run_ref = meter(tenant, events)

      rendered = render(records_for(run_ref, admin)) <> render(gaps_for(tenant, admin))

      refute rendered =~ secret, """
      a credential carried on the harness's own event stream reached a metering
      record (FR-005, SC-008).

      The handler must project the fields it needs off that event, never store
      it. Find the column that carries it -- do not narrow this search.
      """

      assert records_for(run_ref, admin) != [], """
      fixture guard: the metered call wrote NO rows, so the search above ran
      over nothing and would have passed against a leak.
      """
    end

    test "the search would find it -- the oracle is not vacuous", %{
      admin: admin,
      secret: secret,
      tenant: tenant
    } do
      # ⚠️ The control assertion, and this file is worthless without it.
      #
      # Every assertion above is a `refute … =~`. A `render/1` that returned ""
      # for any reason -- a read that finds nothing, a formatter change, a
      # filter that matches no rows -- satisfies all of them. So this plants
      # the sentinel where the search must reach it and proves the search is
      # capable of failing.
      #
      # Planted in `reason_detail` on a real `AccountingGap` rather than in a
      # bare string, so it exercises the same read-and-render path.
      Metering.record_accounting_gap!(
        %{
          tenant_ref: tenant,
          run_ref: "run-control-#{System.unique_integer([:positive])}",
          source: "credential_leak_test",
          source_event_id: "control-#{System.unique_integer([:positive])}",
          reason: :unidentifiable_unit,
          reason_detail: "planted sentinel #{secret}"
        },
        authorize?: false
      )

      rendered = render(gaps_for(tenant, admin))

      assert rendered =~ secret, """
      the control assertion failed: a sentinel deliberately WRITTEN into a
      metering row was not found by the same search the tests above rely on.

      That makes every `refute` in this file vacuous -- they would pass against
      a leaking system. Fix the search, not the assertion.
      """
    end
  end

  describe "🔒 the sentinel is absent from the queued unit (FR-005)" do
    test "a secret the harness echoed does not reach the job's arguments", %{
      secret: secret,
      tenant: tenant
    } do
      run_ref = "run-#{System.unique_integer([:positive])}"

      assert :ok =
               Axonn.ModelAccess.Consumption.record_delegated(
                 %{tenant_ref: tenant, run_ref: run_ref},
                 [
                   init_event(%{"apiKeyHelperText" => "using #{secret}"}),
                   result_event(%{"result" => "Failed to authenticate with #{secret}"})
                 ],
                 :completed
               )

      jobs =
        Axonn.Platform.TestRepo
        |> Oban.Testing.all_enqueued(worker: Axonn.Metering.Workers.MeteringWriter)
        |> Enum.filter(&(get_in(&1.args, ["unit", "run_ref"]) == run_ref))

      assert jobs != [], """
      fixture guard: nothing was queued for this run, so the search below ran
      over no arguments and would have passed against a leak.
      """

      refute render(Enum.map(jobs, & &1.args)) =~ secret, """
      the sentinel credential appears in a queued metering job (FR-005, SC-008).

      The job's arguments are persisted in `oban_jobs` and read back by the
      writer; a credential there is recorded in the database outside every
      table this file searches.
      """
    end
  end

  describe "🔒 the sentinel is absent from the logs (FR-005)" do
    # ⚠️ Logs are the FOURTH surface `FR-005` names -- "MUST NOT record them
    # in logs, run history, telemetry, or metering records" -- and this
    # search was missing from the first draft of this file.
    #
    # It was added because a planted mutation revealed it: routing the secret
    # through the attribution channel put it in a metering record AND on the
    # telemetry event AND, verbatim, into the handler's `Logger.warning`.

    test "an UNATTRIBUTABLE invocation logs the attribution without a credential in it", %{
      secret: secret
    } do
      log =
        ExUnit.CaptureLog.capture_log(fn ->
          # No `tenant_ref`, so `Axonn.ModelAccess.Consumption.record_delegated/3` cannot attribute the
          # consumption and takes the `:unidentifiable_unit` branch -- the one
          # that inspects the whole attribution map into its warning. A metered
          # call never reaches it.
          Axonn.ModelAccess.Consumption.record_delegated(
            %{run_ref: "run-#{System.unique_integer([:positive])}"},
            [init_event(), result_event()],
            :completed
          )

          Oban.drain_queue(queue: :metering_write)
        end)

      assert log =~ "[015 FR-022]", """
      fixture guard: the unattributable-invocation branch did not log at all,
      so the search below ran over an empty string and would have passed
      against a leak.
      """

      refute log =~ secret, """
      the sentinel credential appears in a log line (FR-005, SC-008).

      `FR-005` forbids recording a credential in logs. A log is the surface
      with the widest and least controlled readership -- it reaches aggregators
      and retention outside this application entirely -- so a credential here
      is the hardest leak to withdraw.
      """
    end

    test "an UNFUNDED invocation logs the tenant and run without a credential in them", %{
      secret: secret,
      tenant: tenant
    } do
      # The second gap branch, and the one that only exists on this path: the
      # harness reported no `apiKeySource`, so the funder is unknown, so
      # `FR-032` makes the unit a gap rather than a defaulted row -- and the
      # warning that records it inspects the tenant and the run.
      unfunded = Map.delete(init_event(), "apiKeySource")

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          meter(tenant, [unfunded, result_event()])
        end)

      assert log =~ "[metering/FR-003]", """
      fixture guard: the unfunded-attribution branch did not log at all, so the
      search below ran over an empty string.
      """

      refute log =~ secret, """
      the sentinel credential appears in the unfunded-attribution log line
      (FR-005, SC-008).
      """
    end
  end

  describe "🔒 the sentinel is absent from sandbox-reachable state (FR-005)" do
    # ⚠️ The composed-argv searches for this surface live in the `ex_sandbox`
    # library's own hardening suite, not here.
    #
    # They started in this file and were moved because
    # `library_boundary_test.exs` caught the reference:
    # ⚠️ Named obliquely on purpose: `library_boundary_test.exs` scans raw file
    # text, so spelling the module here -- even in a comment explaining why not
    # to use it -- is itself an offence. That is correct conservatism on the
    # check's part (it cannot tell prose from code, and a lenient version would
    # miss a reference inside a string), so the phrasing bends, not the check.
    #
    # that library's Linux hardening module is PRIVATE (`contracts/
    # boundary.md` publishes only the `ExSandbox.Hardening` behaviour and
    # `ExSandbox.Hardening.Confinement`), and the public behaviour exposes no
    # composition function.
    #
    # The fix was to move the tests, not to widen the public list. This file's
    # own comments cite that boundary, and adding `Linux` to the list to keep a
    # test compiling would turn a private implementation detail into a
    # compatibility promise for test convenience.
    #
    # What stays here is the half that is tenant-shaped and therefore Axonn's,
    # per `012`'s split of mechanism from tenancy.

    test "the delegated CLI's env carries it deliberately -- and it is NOT a sandbox", %{
      secret: secret
    } do
      # The mirror image, and it belongs in this file precisely because it
      # looks like a leak and is not one.
      #
      # A delegated CLI is a control-plane process: it is the thing the platform
      # trusts with the credential (`delegated_cli.ex:255-260`). So the secret
      # IS on its environment, by design. Asserting that here is what keeps the
      # two channels legible as separate -- the day someone routes the CLI
      # through the sandbox path to "unify" them, the test above fails and this
      # one explains why that is not the fix.
      # ⚠️ A scrubbed name is passed ALONGSIDE the credential, deliberately.
      # Without it the scrub assertions below cannot fail: MEASURED, removing
      # both scrub guards from `invocation_env/1` left this test green, because
      # nothing was attempting the override the scrub exists to defeat. A
      # control that is never challenged is not tested.
      #
      # ⚠️ And there are TWO guards, which mask each other. `invocation_env/1`
      # both `Enum.reject`s a scrubbed name out of `supplied` AND appends the
      # scrub last. MEASURED, one at a time:
      #
      #     reject removed, ordering kept   -> scrubbed (9 passed)
      #     ordering removed, reject kept   -> scrubbed (9 passed)
      #     BOTH removed                    -> LEAKS    (1 failed)
      #
      # So a mutation that passes here is evidence about the pair, never about
      # either guard -- the same shape R32 recorded for `--die-with-parent`
      # against `cgroup.kill`. Neither is redundant: the reject stops the pair
      # existing, the ordering decides who wins if it does. Removing "the
      # redundant one" because its mutation passed is how both end up gone.
      env =
        Env.invocation_env([
          {"ANTHROPIC_API_KEY", secret},
          {"CLAUDECODE", "smuggled-back-by-the-caller"}
        ])

      assert {"ANTHROPIC_API_KEY", ^secret} =
               Enum.find(env, fn {name, _} -> name == "ANTHROPIC_API_KEY" end)

      # And the scrub still applies over the top of it, so a caller cannot use
      # the credential channel to smuggle back a scrubbed variable.
      #
      # ⚠️ Asserted on the LAST occurrence, not the first. `Enum.find/2` returns
      # the first match, and MEASURED, that made this assertion blind: moving
      # the scrub from the end of the list to the front -- which is exactly the
      # defect that lets a caller override it -- left the test passing. What
      # matters is which pair wins, and for a port's `:env` that is the last
      # one, so the test must read the list the way the port does.
      for scrubbed <- Env.scrubbed_env_vars() do
        last = env |> Enum.filter(fn {name, _} -> name == scrubbed end) |> List.last()

        assert {^scrubbed, nil} = last, """
        `#{scrubbed}` is not removed from the delegated CLI's environment by the
        LAST pair naming it, so a caller passing it as a credential overrides
        the scrub.
        """
      end
    end
  end

  describe "🔒 the sentinel is absent from the error raised by a malformed entry" do
    # A fifth surface, and the one that does not look like a surface: an
    # EXCEPTION MESSAGE. `invocation_env/2`'s credential list is caller-shaped
    # data, and the two ways of getting its shape wrong both end with the value
    # rendered into a message that the crash report hands to the Logger:
    #
    #   ["NAME=value"]        -> `MuonTrap.Options.validate/4` reaches
    #                            `raise ArgumentError, "invalid environment
    #                            key-value #{inspect(other)}"` (options.ex:249)
    #                            -- the WHOLE string, credential included.
    #   [{"NAME", non_binary}] -> `String.to_charlist/1`, and a
    #                            `FunctionClauseError` whose BLAMED ARGUMENTS
    #                            carry the value.
    #
    # Neither is reachable from a call site today. That is exactly why it is
    # worth pinning: the leak arrives with the first caller that hands this
    # function a list built the `System.cmd` way, and nothing about that call
    # site would look wrong.
    #
    # ⚠️ These search the message for the sentinel rather than asserting that
    # the guard was invoked, for this file's own reason: a test that checks
    # `checked_env_pair!/1` raised proves the guard agreed with itself, never
    # that the value is absent from what a reader ends up seeing.

    test "the `NAME=value` shape names the key and withholds the value" do
      secret = sentinel()

      error =
        assert_raise ArgumentError, fn ->
          Env.invocation_env(["ANTHROPIC_API_KEY=" <> secret])
        end

      message = Exception.message(error)

      refute message =~ secret, """
      A malformed environment entry put the credential into an exception
      message, which the crash report hands to the Logger (FR-005, SC-008).
      """

      assert message =~ "ANTHROPIC_API_KEY", """
      The error withheld the KEY as well as the value. Withholding everything
      makes the mistake unfixable: the caller cannot tell which entry to
      correct, and a key is not a secret.
      """
    end

    test "a non-binary value names the key and withholds the value" do
      secret = sentinel()

      error =
        assert_raise ArgumentError, fn ->
          Env.invocation_env([{"ANTHROPIC_API_KEY", String.to_charlist(secret)}])
        end

      message = Exception.message(error)

      refute message =~ secret
      refute message =~ inspect(String.to_charlist(secret))
      assert message =~ "ANTHROPIC_API_KEY"
    end

    test "a bare binary carrying no `=` is withheld whole, key-shaped or not" do
      # ⚠️ Deliberately word-only, so it would satisfy the environment-name
      # shape the message is allowed to print. An entry with no `=` has no key
      # in it, so there is nothing to name and naming "the key" would mean
      # printing the secret itself.
      secret = "sk_ant_sentinel_" <> Base.encode16(:crypto.strong_rand_bytes(24))

      error = assert_raise ArgumentError, fn -> Env.invocation_env([secret]) end

      refute Exception.message(error) =~ secret
    end

    test "a base32/base64 secret is not read as an assignment by its own padding" do
      # ⚠️ The fourth shape, and the one the first three missed. A secret whose
      # ONLY special character is its trailing `=` padding splits on that
      # padding: `"MZXW6YTB======"` -> `["MZXW6YTB", "====="]`, a word-shaped
      # left half that the label used to print -- the secret minus its padding,
      # emitted by the clause that promises the entry is withheld.
      #
      # `Base.encode32/1` is chosen over `encode64/1` deliberately: its alphabet
      # is `A-Z2-7`, so the body carries no `+` or `/` to disqualify it. That is
      # what makes it the adversarial input rather than a lucky one.
      # Both padding widths, because they take different routes through the
      # split: 9 random bytes pad to a single `=` (right-hand side empty), 11
      # pad to six (right-hand side `"====="`, non-empty). A fix that only
      # tested for an empty right-hand side would pass the first and leak the
      # second.
      for bytes <- [9, 11] do
        secret = Base.encode32(:crypto.strong_rand_bytes(bytes))
        assert String.ends_with?(secret, "="), "the input must carry padding to test the padding"

        error = assert_raise ArgumentError, fn -> Env.invocation_env([secret]) end
        message = Exception.message(error)

        refute message =~ secret

        # And not the unpadded body either, which is the half that actually
        # leaked.
        body = String.trim_trailing(secret, "=")

        refute message =~ body, """
        The entry was reported by the text to the left of its own base32
        padding, so the message printed the secret with only its `=` characters
        removed. Input padded with #{String.length(secret) - String.length(body)} `=`.
        """
      end
    end

    test "a long word-shaped name is withheld even though it is name-shaped" do
      # The other half of the pair, and the one `padding_only?/1` cannot catch:
      # a value smuggled into the NAME position of a tuple, carrying no `=` at
      # all. Nothing about its shape disqualifies it -- only its length does.
      secret = "sk_ant_sentinel_" <> Base.encode16(:crypto.strong_rand_bytes(24))
      assert String.length(secret) > 40, "the input must exceed the printable bound"

      error =
        assert_raise ArgumentError, fn ->
          Env.invocation_env([{secret, :not_a_binary}])
        end

      refute Exception.message(error) =~ secret
    end
  end

  describe "⚠️ run history is not yet a searchable surface" do
    test "no run-history store exists, so SC-008's fourth surface is NOT DEMONSTRATED" do
      # ⚠️ This is a third outcome recorded as a test, not a pass dressed as
      # one. `SC-008` names four surfaces; this file can search three.
      #
      # It asserts the store's ABSENCE so that it fails the moment `007` lands.
      # A reader who deletes this test to make a build green has removed the
      # only thing that will ask for the fourth search to be written.
      refute Code.ensure_loaded?(Axonn.Runs), """
      `Axonn.Runs` now exists, so run history IS a searchable surface and
      `SC-008`'s fourth search is no longer optional.

      Add it to this file: execute a metered run with the sentinel credential,
      then search the persisted run record -- every field, rendered -- exactly
      as the metering search above does. Then delete this test.
      """
    end
  end

  # -- helpers ---------------------------------------------------------------

  # Renders any term to a searchable string. `inspect/2` with `limit: :infinity`
  # and `printable_limit: :infinity` because both default to truncating, and a
  # truncated render silently shortens the haystack -- a leak past the cutoff
  # would read as absent.
  defp render(term), do: inspect(term, limit: :infinity, printable_limit: :infinity)

  # ⚠️ `register/2` stood here and wrote the sentinel into
  # `Axonn.ModelAccess.Credential` before each search. The resource is removed
  # (`model-access/FR-004`–`FR-006`, `015-FR-024` withdrawn), and it had already
  # stopped being on any route the metering path reads. Every search that
  # needed the needle to be reachable plants it on the harness's own event or
  # on a real `AccountingGap` instead.

  # The harness's own event shapes, as `015` measured them off v2.1.41 -- the
  # same ones `delegated_metering_test.exs` scripts its launcher double with.
  # ⚠️ `apiKeySource` casing and value are both load-bearing: `"none"` means no
  # API key was used, and DELETING the key means the funder is unknown, which
  # is the branch the unfunded-gap log test drives.
  defp init_event(fields \\ %{}) do
    Map.merge(
      %{
        "type" => "system",
        "subtype" => "init",
        "apiKeySource" => "ANTHROPIC_API_KEY",
        "model" => "claude-sonnet-4-5-20250929",
        "session_id" => "sess-#{System.unique_integer([:positive])}"
      },
      fields
    )
  end

  defp result_event(fields \\ %{}) do
    Map.merge(
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => false,
        "session_id" => "sess-#{System.unique_integer([:positive])}",
        "uuid" => Ash.UUID.generate(),
        "total_cost_usd" => 0.0421,
        "usage" => %{"input_tokens" => 100, "output_tokens" => 20},
        "result" => "the design"
      },
      fields
    )
  end

  # Through `Axonn.ModelAccess.Consumption.record_delegated/3`, the function the CLI backend
  # calls, with the harness's own events -- so what is searched is what the
  # ledger builds from them, not a hand-built reading of them.
  defp meter(tenant_ref, events \\ nil) do
    run_ref = "run-#{System.unique_integer([:positive])}"

    Axonn.ModelAccess.Consumption.record_delegated(
      %{
        tenant_ref: tenant_ref,
        run_ref: run_ref,
        interaction_ref: "stage-#{System.unique_integer([:positive])}:execute"
      },
      events || [init_event(), result_event()],
      :completed
    )

    Oban.drain_queue(queue: :metering_write)

    run_ref
  end

  defp records_for(run_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.read!(actor: admin)
  end

  defp gaps_for(tenant_ref, admin) do
    Metering.AccountingGap
    |> Ash.Query.filter(tenant_ref == ^tenant_ref)
    |> Ash.read!(actor: admin)
  end
end
