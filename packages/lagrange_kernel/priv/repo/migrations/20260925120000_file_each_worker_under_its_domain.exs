defmodule Lagrange.Repo.Migrations.FileEachWorkerUnderItsDomain do
  @moduledoc """
  Points every job that has not finished at its worker's new module name.

  Each Oban worker now lives under the domain whose state it changes
  (`Axonn.<Domain>.Workers.<Name>`), and a job row names its worker as a
  string. A row still naming the old module would never run: Oban cannot load
  it, so every attempt fails until the job is discarded. The rows that can
  still run -- `available`, `scheduled`, `retryable`, `executing` and
  `suspended` -- are rewritten. `completed`, `discarded` and `cancelled` rows
  keep the name they ran under.

  `executing` is included because a job that was running when the old release
  stopped is rescued back to `available` by the new one, under whatever name
  the row holds.

  `down/0` restores the old names on the same states.
  """
  use Ecto.Migration

  @live_states ~w(available scheduled retryable executing suspended)

  @renames [
    {"Agents", ~w(RunStageWorker RunReconcileWorker RawCaptureSweepWorker StartHeldBriefWorker)},
    {"Design",
     ~w(DesignRequestWorker PlanningWorker BackendGenerationWorker TemplatePreviewWorker)},
    {"Sandbox",
     ~w(DeploymentWorker ColdStartWorker IdleSandboxSweepWorker InstallApplicationSecretsWorker ApplyEgressWorker RequestActivityScrapeWorker)},
    {"Routing",
     ~w(DomainVerificationWorker DomainVerificationExpiryWorker PruneAuthorizationRecords EmailDomainVerificationWorker)},
    {"Accounts",
     ~w(EmailDomainVerificationExpiryWorker NotifyMembershipWorker NotifyRunFailureWorker NotifyEnvironmentStoppedWorker)},
    {"Metering", ~w(MeteringWriter)},
    {"Tenancy", ~w(TenancyReconciler StrandedTenantDiscard)}
  ]

  @doc "Each `{old, new}` worker name this migration rewrites."
  def renames do
    for {domain, names} <- @renames, name <- names do
      {"Axonn.Workers.#{name}", "Axonn.#{domain}.Workers.#{name}"}
    end
  end

  def up, do: rewrite(renames())

  def down, do: rewrite(Enum.map(renames(), fn {old, new} -> {new, old} end))

  defp rewrite(pairs) do
    {from, to} = Enum.unzip(pairs)

    repo().query!(
      """
      UPDATE oban_jobs AS j
         SET worker = m.to_name
        FROM unnest($1::text[], $2::text[]) AS m(from_name, to_name)
       WHERE j.worker = m.from_name
         AND j.state::text = ANY($3::text[])
      """,
      [from, to, @live_states]
    )
  end
end
