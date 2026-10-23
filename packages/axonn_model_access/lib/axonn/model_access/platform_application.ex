defmodule Axonn.Platform.Application do
  @moduledoc """
  What every product runs at boot and the processes it starts, in order
  (`platform/FR-052`).
  """

  @queues [
    tenant_work: 10,
    stages: 10,
    run_reconcile: 1,
    experiments: 1,
    trigger_convergence: 4,
    notifications: 5,
    identity_mail: 2,
    effects: 5,
    metering_write: 10,
    billing_events: 2,
    tenancy_reconcile: 1,
    tenant_purge: 1,
    content_backfill: 1,
    hosting_reconcile: 1
  ]

  @crontab [
    {"* * * * *", Axonn.Engine.Workers.RunReconcileWorker},
    {"* * * * *", Axonn.Engine.Workers.BudgetLiftWorker},
    {"*/15 * * * *", Axonn.Tenancy.Workers.TenancyReconciler},
    {"*/15 * * * *", Axonn.Engine.Evals.Experiments.GuardrailWorker},
    {"*/15 * * * *", Axonn.Accounts.Workers.PasskeyChallengeExpiryWorker},
    {"*/15 * * * *", Axonn.Operators.Workers.PasskeyChallengeExpiryWorker},
    {"17 4 * * *", Axonn.Engine.Workers.RawCaptureSweepWorker},
    {"47 4 * * *", Axonn.Engine.Workers.CompactRunHistoryWorker},
    {"13 * * * *", Axonn.Billing.Workers.RenewalSweep}
  ]

  @doc """
  The checks a product runs before its tree starts: tracing attached when
  configured, the delegated CLI launchable where agents run, and a stop
  grace above the harness's own escalation. Raises on a misconfigured node.
  """
  @spec boot!() :: :ok
  def boot! do
    :ok = Axonn.Tracing.setup()
    _ = Axonn.Engine.Roles.Model.Guard.verify_at_boot!()
    :ok = Axonn.Engine.Runtime.verify_stop_grace!()
  end

  @doc """
  The Oban config of a product on `repo`: every queue a platform, engine or
  model-access worker names, the fair engine, pruning, rescue and the
  platform's and engine's sweeps. `overrides` sets any key; its `queues:`
  merge into the defaults, so a product adds a queue or changes a limit.
  """
  @spec oban_config(module(), keyword()) :: keyword()
  def oban_config(repo, overrides \\ []) do
    {queues, overrides} = Keyword.pop(overrides, :queues, [])

    Keyword.merge(
      [
        repo: repo,
        engine: Axonn.Tenancy.FairEngine,
        queues: Keyword.merge(@queues, queues),
        plugins: [
          {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 3},
          {Oban.Plugins.Lifeline, rescue_after: :timer.hours(2)},
          {Oban.Plugins.Cron, crontab: @crontab}
        ]
      ],
      overrides
    )
  end

  @doc """
  The children of a product whose repo is `repo` and whose Ash domains are
  `domains`.

  Options: `:oban`, the Oban config (default `oban_config/2` over
  `config :<otp_app>, Oban`), and `:otp_app`, the app whose resources
  authenticate and whose Oban config is read (default the repo's).
  """
  @spec children(module(), [module()], keyword()) :: [
          Supervisor.child_spec() | {module(), term()} | module()
        ]
  def children(repo, domains, opts \\ []) do
    otp_app = Keyword.get_lazy(opts, :otp_app, fn -> repo.config()[:otp_app] end)

    oban =
      Keyword.get_lazy(opts, :oban, fn ->
        oban_config(repo, Axonn.Config.get_env(otp_app, Oban, []))
      end)

    [
      repo,
      {Phoenix.PubSub, name: Axonn.Platform.Config.pubsub()},
      {Task.Supervisor, name: Axonn.TaskSupervisor},
      {Oban, AshOban.config(domains, oban)},
      Supervisor.child_spec({Task, fn -> Axonn.Platform.Repo.PoolSize.check(repo) end},
        id: :repo_pool_check,
        restart: :temporary
      ),
      Axonn.Platform.Supervisor,
      Axonn.Engine.Supervisor,
      Axonn.ModelAccess.Supervisor,
      Supervisor.child_spec({Task, &resume_interrupted_steps/0},
        id: :resume_interrupted_steps,
        restart: :temporary
      ),
      {AshAuthentication.Supervisor, [otp_app: otp_app]}
    ]
  end

  defp resume_interrupted_steps do
    if Axonn.Config.get_env(:axonn, :resume_interrupted_steps?, true),
      do: Axonn.Engine.Flow.Resume.interrupted()
  end
end
