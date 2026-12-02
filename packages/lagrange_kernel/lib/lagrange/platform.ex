defmodule Lagrange.Platform do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [
      Lagrange.Platform.Application,
      Lagrange.Platform.Config,
      Lagrange.Platform.Drain,
      Lagrange.Platform.Repo,
      Lagrange.Tenancy
    ]

  @moduledoc """
  The one child a product's `Application` supervises (`platform/FR-086`). It runs
  the boot checks and then starts everything the platform runs, the repo first, in
  one order under `:one_for_one`, each extension's children under a supervisor of
  their own (`platform/FR-339`). A product's own children go ahead of it to
  outlive the job queue, or after it to use what it started.

      children = [{Lagrange.Platform, product: MyApp.Product}, MyAppWeb.Endpoint]

  Options: `:product`, the product definition, which `config :lagrange_kernel,
  :product` must also name; `:oban`, overrides `oban_config/2` merges over
  `config :<otp_app>, Oban`; `:domains`, the domains whose triggers the job queue
  schedules, by default every running package's and the product's.
  """
  @moduledoc tier: :public

  use Supervisor

  alias Lagrange.Platform.Application, as: Boot

  @doc false
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @doc """
  Runs the boot checks and, once they pass, each extension's `boot/0`, as this
  child does before it starts anything, and returns each failure's message:
  `[]` when the release can boot.
  """
  @spec verify() :: [String.t()]
  def verify, do: Boot.verify()

  @impl Supervisor
  def init(opts) do
    :ok = same_product!(Keyword.fetch!(opts, :product))
    :ok = Boot.check_boot!()
    :ok = bound_heaps()

    repo = Lagrange.Platform.Config.repo()
    oban = oban(repo, opts)

    domains = Keyword.get_lazy(opts, :domains, &Lagrange.Config.ash_domains/0)

    Supervisor.init(tree(repo, domains, oban: oban), strategy: :one_for_one)
  end

  defp same_product!(product) do
    case Lagrange.Config.fetch_env(:lagrange_kernel, :product) do
      {:ok, held} when held != product ->
        raise ArgumentError,
              "the platform child names #{inspect(product)}, and `config :lagrange_kernel, " <>
                "product:` holds #{inspect(held)}. Name one product in both."

      _same_or_unset ->
        :ok
    end
  end

  defp bound_heaps do
    bytes = Lagrange.Platform.Config.max_heap_mb() * 1024 * 1024
    words = div(bytes, :erlang.system_info(:wordsize))
    %{size: held} = :erlang.system_info(:max_heap_size)

    if words > 0 and (held == 0 or words < held) do
      :erlang.system_flag(:max_heap_size, %{size: words, kill: true, error_logger: true})
    end

    :ok
  end

  # The pool's size is derived from `config :<otp_app>, Oban`, so what the child
  # adds is written there before the repo starts.
  defp oban(repo, opts) do
    otp_app = repo.config()[:otp_app]
    suite = Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Platform.Suite, [])

    overrides =
      otp_app
      |> Lagrange.Config.get_env(Oban, [])
      |> Keyword.merge(Keyword.get(opts, :oban, []))
      |> Keyword.merge(Keyword.get(suite, :oban, []))

    Application.put_env(otp_app, Oban, overrides)
    oban_config(repo, overrides)
  end

  @doc """
  The Oban config of a product on `repo`: the kernel's and each registered
  extension's queues and crontab whose capability the product holds, the
  fair engine, pruning and rescue. `overrides` sets any key; its `queues:`
  merge into the defaults, so a product adds a queue or changes a limit, and
  its `crontab:` adds to the packages' schedules.
  """
  @spec oban_config(module() | nil, keyword()) :: keyword()
  def oban_config(repo, overrides \\ []) do
    {queues, overrides} = Keyword.pop(overrides, :queues, [])
    {crontab, overrides} = Keyword.pop(overrides, :crontab, [])

    Keyword.merge(
      [
        repo: repo,
        engine: Lagrange.Tenancy.FairEngine,
        queues: Keyword.merge(Keyword.new(Boot.gathered(:queues)), queues),
        plugins: [
          {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 3},
          {Oban.Plugins.Lifeline, rescue_after: :timer.minutes(10)},
          {Oban.Plugins.Cron, crontab: Boot.gathered(:crontab) ++ crontab}
        ]
      ],
      overrides
    )
  end

  @doc false
  @spec tree(module(), [module()], keyword()) :: [
          Supervisor.child_spec() | {module(), term()} | module()
        ]
  def tree(repo, domains, oban: oban) do
    bulkheads =
      for {extension, children} <- Boot.children(oban),
          do: {Lagrange.Platform.Bulkhead, extension: extension, children: children}

    [
      repo,
      {Phoenix.PubSub, name: Lagrange.Platform.Config.pubsub()},
      {Task.Supervisor, name: Lagrange.TaskSupervisor},
      {Oban, domains |> AshOban.config(oban) |> Lagrange.Platform.Drain.paused()},
      Lagrange.Platform.JobKeeper,
      Supervisor.child_spec({Task, fn -> Lagrange.Platform.Repo.PoolSize.check(repo) end},
        id: :repo_pool_check,
        restart: :temporary
      )
    ] ++
      bulkheads ++
      [
        {Lagrange.Platform.Drain, stages: fn -> Boot.gathered(:running) end},
        {AshAuthentication.Supervisor, [otp_app: :lagrange_kernel]},
        Supervisor.child_spec(
          {Task,
           fn ->
             if repo.config()[:pool] != Ecto.Adapters.SQL.Sandbox,
               do: Boot.warn_waiting(repo, oban)
           end},
          id: :waiting_jobs_check,
          restart: :temporary
        )
      ]
  end
end
