defmodule Lagrange.Hosting.CredentialProbe.SecretsTest do
  @moduledoc """
  The credential probe's table belongs to a supervised process, not to whichever
  caller reached it first.

  ## Why this is worth a suite of its own

  The table used to be created inside `Lagrange.Hosting.CredentialProbe`'s own
  `ensure_table/0`, by the first caller to find it missing. Nothing about that is
  visible from a single-process test, and it fails in two ways:

    * the winner *owns* the table, so every issued secret disappears when that
      process exits — and the probe provisions from the test process while
      `running_sandbox/1`'s `on_exit` callback tears down from another, so the
      creator is routinely not the survivor,
    * two callers create it at once and the loser raises `table name already
      exists`, which the old code rescued — hiding the raise while leaving the
      ownership defect untouched.

  ⚠️ The obvious test — hammer `provision/1` and assert nothing raises — is not
  written here. It needs a live PostgreSQL and fails only once in a few hundred
  runs against the broken code, which makes it a gate that flakes rather than a
  gate. The property that removes both failures is ownership, and ownership is
  something a single assertion can state exactly.
  """
  use ExUnit.Case, async: true
  # guards: 40ab01f01, the probe's secret table dies with the first caller that made it

  alias Lagrange.Hosting.CredentialProbe.Secrets

  @tag subject: "Lagrange.Hosting.CredentialProbe.Secrets/table-exists-before-any-caller-asks"
  test "the table exists before any caller asks for it" do
    refute :ets.whereis(Secrets) == :undefined,
           """
           The credential probe's table is absent while the application is
           running, so the next `provision/1` or `read_credential/1` creates it —
           and the caller that does becomes its owner.
           """
  end

  @tag subject: "Lagrange.Hosting.CredentialProbe.Secrets/owner-supervised-process-caller"
  test "its owner is the supervised process, not a caller" do
    owner = :ets.info(Secrets.table(), :owner)

    assert owner == Process.whereis(Secrets),
           """
           The table is owned by #{inspect(owner)} rather than by the supervised
           process. An ETS table dies with its owner, so every sandbox's secret
           goes with whichever process happened to create it.
           """

    assert Process.alive?(owner)
  end

  @tag subject: "Lagrange.Hosting.CredentialProbe.Secrets/survives-caller-reads-exits"
  test "it survives a caller that reads it and then exits" do
    # `Task.async/1` gives a process that is definitely gone by the time the
    # assertion runs, which is the shape of an ExUnit test process or a web
    # request — the owners the old code would have picked.
    tid = Task.async(fn -> Secrets.table() end) |> Task.await()

    assert :ets.info(tid, :size) != :undefined,
           "the table vanished with the process that read it"
  end

  # ⚠️ No test stops the application to watch `table/0` raise. Stopping the application
  # is a mutation of state every other test in this suite shares, which is the
  # class of defect this file exists to close; the raise is a message, not a
  # boundary, and it is not worth buying with a global.
end
