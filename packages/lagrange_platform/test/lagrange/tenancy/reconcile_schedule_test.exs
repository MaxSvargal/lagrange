defmodule Lagrange.Tenancy.ReconcileScheduleTest do
  @moduledoc """
  The sweep runs as often as the refusal says it does (017 `FR-052`).

  `FR-052` permits a stranded name to be freed by a platform sweep on one
  condition:

  > If the delay is chosen, the refusal a user sees MUST say that the name will
  > free itself, and roughly when.

  `Lagrange.Accounts.OrganizationCreation.Refused` and the refusal a person sees
  read `Lagrange.Tenancy.stranded_sweep_minutes/0`. The sweep itself is a crontab
  entry in `config/config.exs`, evaluated before that module is compiled, so
  the number is written twice and drift is silent. This test compares the two.

  ## Why it reads the file and not `Application.get_env/2`

  ⚠️ `config/test.exs` replaces the `Oban` key outright (`[testing: :manual]`),
  so the runtime value says nothing about what a deployment schedules; a test
  asserting on it would pass with the crontab entry deleted.

  The file is the artefact that ships, so the file is what is read. The cost is
  that this test knows the config's syntax, and it says so loudly when the shape
  it expects is absent rather than quietly reporting the schedule missing.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the stranded-name sweep runs as often as the refusal promises

  @config Path.expand("../../../../../config/config.exs", __DIR__)
  @entry ~r/\{"(?<schedule>[^"]+)",\s*Lagrange\.Tenancy\.Workers\.TenancyReconciler\}/

  @tag subject: "Lagrange.Tenancy/crontab-entry-matches-interval-refusal"
  test "the crontab entry matches the interval the refusal promises" do
    source = File.read!(@config)

    found = Regex.named_captures(@entry, source)

    assert found,
           """
           No crontab entry for `Lagrange.Tenancy.Workers.TenancyReconciler` in #{@config}.

           Either it was removed, or `Oban.Plugins.Cron`'s entry syntax changed
           and this test can no longer see it. Both need a person.

           If it was removed: nothing else frees a stranded name, so the refusal
           `:name_recovering` would tell a person the name will come free and
           nothing would ever make that true -- which is `FR-052`'s original
           defect with an apology attached.
           """

    expected = "*/#{Lagrange.Tenancy.stranded_sweep_minutes()} * * * *"

    assert found["schedule"] == expected,
           """
           The sweep is scheduled `#{found["schedule"]}` and the refusal a
           person reads promises #{Lagrange.Tenancy.stranded_sweep_minutes()} minutes (`#{expected}`).

           One of the two is wrong, and a person waiting for a name is the one
           who finds out.
           """
  end
end
