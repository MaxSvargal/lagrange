defmodule Lagrange.Platform.Application do
  @moduledoc """
  What every product runs at boot and the processes it starts, in order
  (`platform/FR-052`).
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  alias Lagrange.Product.Declaration

  require Logger

  @doc """
  The checks a product runs before its tree starts: the product declaration
  loaded and every boot check passed over it (`platform/FR-068`), the
  identity and de-identification keys set (`platform/FR-070`), tracing
  attached when configured, the delegated CLI launchable where agents run,
  and a stop grace above the harness's own escalation. Raises on a
  misconfigured node.
  """
  @spec boot!() :: :ok
  def boot! do
    :ok = check!(checks())
    :ok = Lagrange.Tracing.setup()
    _ = Lagrange.Engine.Roles.Model.Guard.verify_at_boot!()
    :ok = Lagrange.Engine.Runtime.verify_stop_grace!()
  end

  @doc """
  Loads the configured product declaration and runs each of `checks` over it
  (`nil` when it did not load); raises once listing every failure.
  """
  @spec check!([(Declaration.t() | nil -> :ok | {:error, String.t()})]) :: :ok
  def check!(checks) do
    {declaration, loaded} = load_declaration()

    case loaded ++ for(check <- checks, {:error, message} <- [check.(declaration)], do: message) do
      [] ->
        :ok

      failures ->
        raise ArgumentError,
              "this release cannot boot:\n\n" <> Enum.map_join(failures, "\n\n", &("  * " <> &1))
    end
  end

  defp checks do
    [
      read(&Lagrange.Accounts.IdentityUrl.base_url/0),
      read(&Lagrange.Mailer.Identity.from/0),
      read(&Lagrange.Metering.Changes.DeidentifyTenantRecords.key/0),
      fn _declaration ->
        if Lagrange.Billing.Rates.both_keys_set?() do
          Logger.warning(
            "`config :lagrange_platform, Lagrange.Billing.Rates, rates:` is ignored: " <>
              "`Lagrange.Billing, rates:` is set. Remove the old key."
          )
        end

        :ok
      end
    ]
  end

  defp read(reader) do
    fn _declaration ->
      try do
        _ = reader.()
        :ok
      rescue
        error -> {:error, error |> Exception.message() |> String.trim()}
      end
    end
  end

  defp load_declaration do
    case Lagrange.Config.fetch_env(:lagrange_platform, :product) do
      :error ->
        {nil,
         [
           "`config :lagrange_platform, product:` is unset. Set it in `config/config.exs` " <>
             "to the module that uses `Lagrange.Product`."
         ]}

      {:ok, product} ->
        if is_atom(product) and Code.ensure_loaded?(product) and
             Spark.Dsl.is?(product, Lagrange.Product) do
          {Declaration.load!(), []}
        else
          {nil,
           [
             "`config :lagrange_platform, product:` names #{inspect(product)}, which is not a " <>
               "product declaration: no module that uses `Lagrange.Product`. Set it in " <>
               "`config/config.exs`."
           ]}
        end
    end
  end

  @doc """
  The Oban config of a product on `repo`: every queue a platform, engine or
  model-access worker names, the fair engine, pruning, rescue and the
  platform's and engine's sweeps. `overrides` sets any key; its `queues:`
  merge into the defaults, so a product adds a queue or changes a limit, and
  its `crontab:` adds to the packages' schedules.
  """
  @spec oban_config(module(), keyword()) :: keyword()
  def oban_config(repo, overrides \\ []) do
    {queues, overrides} = Keyword.pop(overrides, :queues, [])
    {crontab, overrides} = Keyword.pop(overrides, :crontab, [])
    platform = Lagrange.Platform.Config.jobs()
    engine = Lagrange.Engine.Config.jobs()

    Keyword.merge(
      [
        repo: repo,
        engine: Lagrange.Tenancy.FairEngine,
        queues: platform[:queues] |> Keyword.merge(engine[:queues]) |> Keyword.merge(queues),
        plugins: [
          {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 3},
          {Oban.Plugins.Lifeline, rescue_after: :timer.hours(2)},
          {Oban.Plugins.Cron, crontab: platform[:crontab] ++ engine[:crontab] ++ crontab}
        ]
      ],
      overrides
    )
  end

  @doc """
  The children of a product whose repo is `repo` and whose Ash domains are
  `domains`.

  Options: `:oban`, the Oban config (default `oban_config/2` over
  `config :<otp_app>, Oban`), and `:otp_app`, the app whose Oban config is
  read (default the repo's).

  Raises when a registered flow's step names a queue `:oban` does not run
  (`agents/FR-494`).
  """
  @spec children(module(), [module()], keyword()) :: [
          Supervisor.child_spec() | {module(), term()} | module()
        ]
  def children(repo, domains, opts \\ []) do
    otp_app = Keyword.get_lazy(opts, :otp_app, fn -> repo.config()[:otp_app] end)

    oban =
      Keyword.get_lazy(opts, :oban, fn ->
        oban_config(repo, Lagrange.Config.get_env(otp_app, Oban, []))
      end)

    if is_list(oban[:queues]), do: :ok = Lagrange.Engine.Flow.Runner.verify_queues!(oban[:queues])

    [
      Supervisor.child_spec(Lagrange.Storage.Repository.Guard, id: :repository_guard),
      repo,
      {Phoenix.PubSub, name: Lagrange.Platform.Config.pubsub()},
      {Task.Supervisor, name: Lagrange.TaskSupervisor},
      {Oban, domains |> AshOban.config(oban) |> Lagrange.Platform.Drain.paused()},
      Supervisor.child_spec({Task, fn -> Lagrange.Platform.Repo.PoolSize.check(repo) end},
        id: :repo_pool_check,
        restart: :temporary
      ),
      Lagrange.Platform.Supervisor,
      Lagrange.Engine.Supervisor,
      Lagrange.ModelAccess.Supervisor,
      {Lagrange.Platform.Drain, stages: fn -> Lagrange.Engine.StageRunner.running() end},
      Supervisor.child_spec({Task, &resume_interrupted_steps/0},
        id: :resume_interrupted_steps,
        restart: :temporary
      ),
      {AshAuthentication.Supervisor, [otp_app: :lagrange_platform]}
    ]
  end

  defp resume_interrupted_steps do
    if Lagrange.Config.get_env(:lagrange_model_access, :resume_interrupted_steps?, true),
      do: Lagrange.Engine.Flow.Resume.interrupted()
  end
end
