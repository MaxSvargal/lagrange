defmodule Lagrange.Platform.Application do
  @moduledoc """
  What every product runs at boot and the processes it starts, in order
  (`platform/FR-052`): the kernel, then each registered extension
  (`platform/FR-072`).
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  alias Lagrange.Extension
  alias Lagrange.Product.{Declaration, Info}

  require Logger

  @doc "The extensions a product without an `extensions` section runs: the installed packages' `default:` ones."
  @spec default_extensions() :: [module()]
  def default_extensions, do: Lagrange.Platform.Config.installed_extensions(:default)

  @doc false
  @spec extensions() :: [{module(), keyword()}]
  def extensions, do: extensions(product())

  @doc "The extensions `product` runs."
  @spec extensions(module() | nil) :: [{module(), keyword()}]
  def extensions(product) do
    case product && Info.extensions(product) do
      nil -> Enum.map(default_extensions(), &{&1, []})
      registered -> Enum.map(registered, &{&1.module, &1.options})
    end
  end

  @doc "Every module whose callbacks `product` gathers: the kernel's, always-on, then registered."
  @spec contributors(module() | nil) :: [module()]
  def contributors(product) do
    kernel = Lagrange.Platform.Config.installed_extensions(:always) ++ [Lagrange.Platform.Kernel]
    kernel ++ Enum.map(extensions(product), &elem(&1, 0))
  end

  defp contributors do
    kernel = Lagrange.Platform.Config.installed_extensions(:always) ++ [Lagrange.Platform.Kernel]
    Enum.map(kernel, &{&1, []}) ++ extensions()
  end

  defp product do
    with {:ok, product} <- Lagrange.Config.fetch_env(:lagrange_kernel, :product),
         true <- is_atom(product) and Code.ensure_loaded?(product),
         true <- Spark.Dsl.is?(product, Lagrange.Product) do
      product
    else
      _ -> nil
    end
  end

  defp held do
    declared = if product(), do: Info.capabilities(product()), else: []
    Enum.uniq(declared ++ Enum.flat_map(contributors(), &Extension.get(elem(&1, 0), :provides)))
  end

  defp gathered(callback, oban \\ nil) do
    held = held()

    for {extension, options} <- contributors(),
        entry <- Extension.get(extension, callback, arguments(callback, options, oban)),
        entry = held_entry(entry, held),
        entry != nil,
        do: entry
  end

  defp arguments(:children, options, oban), do: [Keyword.put(options, :oban, oban)]
  defp arguments(_callback, _options, _oban), do: []

  defp held_entry({:capability, capability, entry}, held),
    do: if(capability in held, do: entry)

  defp held_entry(entry, _held), do: entry

  @type outcome :: :ok | {:warn, String.t()} | {:error, String.t()}
  @type check :: (Declaration.t() | nil -> outcome | [outcome])
  @type result :: %{check: String.t(), status: :ok | :warn | :fail | :skip, fix: String.t() | nil}

  @doc """
  The checks a product runs before its tree starts: the product declaration
  loaded and every boot check passed over it (`platform/FR-068`), the
  identity and de-identification keys set (`platform/FR-070`) and each
  extension's boot checks; then each extension's `boot/0`. Raises on a
  misconfigured node.
  """
  @spec boot!() :: :ok
  def boot! do
    _ = Lagrange.Platform.Config.adopt_platform_keys()
    :ok = check!(checks())

    Enum.each(contributors(), fn {extension, _options} ->
      :ok = Extension.get(extension, :boot)
    end)
  end

  @doc """
  Loads the configured product declaration and runs each of `checks` over it
  (`nil` when it did not load); raises once listing every failure.
  """
  @spec check!([check() | {atom(), check()}]) :: :ok
  def check!(checks) do
    results = run(checks, [])
    for %{status: :warn, fix: message} <- results, do: Logger.warning(message)

    case for(%{status: :fail, fix: message} <- results, do: message) do
      [] ->
        :ok

      failures ->
        raise ArgumentError,
              "this release cannot boot:\n\n" <> Enum.map_join(failures, "\n\n", &("  * " <> &1))
    end
  end

  @doc false
  @spec diagnose([String.t()]) :: [result()]
  def diagnose(skip \\ []), do: run(checks(), skip)

  @doc "Prints the `diagnose/0` lines and halts non-zero when one fails: `bin/<release> eval` runs it."
  @spec doctor!() :: :ok
  def doctor! do
    results = diagnose()
    Enum.each(results, &IO.puts(line(&1)))
    if Enum.any?(results, &(&1.status == :fail)), do: System.halt(1), else: :ok
  end

  @doc false
  @spec line(result()) :: String.t()
  def line(%{check: check, status: status, fix: fix}),
    do:
      Enum.join(
        Enum.reject([status, check, fix && Enum.join(String.split(fix), " ")], &is_nil/1),
        " "
      )

  defp run(checks, skip) do
    {declaration, loaded} = load_declaration()

    named = [
      {:product, fn _declaration -> Enum.map(loaded, &{:error, &1}) end}
      | Enum.map(checks, &named/1)
    ]

    for {name, check} <- named,
        outcome <- if(to_string(name) in skip, do: [:skip], else: outcomes(check, declaration)),
        do: result(to_string(name), outcome)
  end

  defp named({name, check}), do: {name, check}
  defp named(check), do: {:check, check}

  defp outcomes(check, declaration) do
    case Enum.reject(List.wrap(check.(declaration)), &(&1 == :ok)) do
      [] -> [:ok]
      problems -> problems
    end
  rescue
    error -> [{:error, error |> Exception.message() |> String.trim()}]
  end

  defp result(check, :ok), do: %{check: check, status: :ok, fix: nil}
  defp result(check, :skip), do: %{check: check, status: :skip, fix: nil}
  defp result(check, {:warn, message}), do: %{check: check, status: :warn, fix: message}
  defp result(check, {:error, message}), do: %{check: check, status: :fail, fix: message}

  defp checks do
    [
      identity_base_url: read(&Lagrange.Accounts.IdentityUrl.base_url/0),
      identity_from: read(&Lagrange.Mailer.Identity.from/0),
      deidentification_key: read(&Lagrange.Metering.Changes.DeidentifyTenantRecords.key/0),
      default_extensions: fn _declaration -> left_out_defaults() end,
      queues: fn _declaration -> conflicts() end,
      capabilities: fn _declaration -> missing_capabilities() end,
      ash_domains: fn _declaration -> stale_ash_domains() end,
      config_keys: fn _declaration -> invalid_config_keys() end,
      inbound_routes: &unrouted_sources/1,
      moved_keys: fn _declaration -> moved_keys() end
    ] ++ extension_checks()
  end

  defp moved_keys do
    case Lagrange.Platform.Config.platform_keys() do
      [] ->
        :ok

      keys ->
        {:warn,
         "`config :lagrange_platform` keys " <>
           Enum.map_join(keys, ", ", &inspect/1) <>
           " are read for one more pin: move them to `config :lagrange_kernel`."}
    end
  end

  defp extension_checks do
    for {extension, _options} <- contributors(),
        {name, check} <- Extension.get(extension, :boot_checks) do
      {"#{inspect(extension)}.#{name}",
       fn _declaration ->
         case check.() do
           :ok -> :ok
           {level, message} -> {level, "#{inspect(extension)} #{name}: #{message}"}
         end
       end}
    end
  end

  defp left_out_defaults do
    registered = product() && Info.extensions(product())
    acknowledged = if registered, do: Info.left_out(product()), else: []

    for extension <- default_extensions(),
        registered != nil,
        extension not in acknowledged,
        not Enum.any?(registered, &(&1.module == extension)) do
      {:warn,
       "the product's `extensions` section leaves out #{inspect(extension)}, which a product " <>
         "without the section runs. Register it if the product needs it, or name it in the " <>
         "section's `leaves_out` if it does not."}
    end
  end

  defp conflicts do
    queues =
      for {extension, _options} <- contributors(),
          entry <- Extension.get(extension, :queues),
          {queue, limit} = unwrap(entry),
          do: {queue, limit, extension}

    capabilities =
      for {extension, _options} <- contributors(),
          capability <- Extension.get(extension, :provides),
          do: {capability, extension}

    queue_conflicts =
      for {queue, entries} <- Enum.group_by(queues, &elem(&1, 0)),
          entries |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length() > 1 do
        {:error,
         "the queue #{inspect(queue)} is declared with different limits: " <>
           Enum.map_join(entries, ", ", fn {_queue, limit, ext} ->
             "#{limit} by #{inspect(ext)}"
           end) <>
           ". Give it one limit, or override it in `config :<otp_app>, Oban, queues:`."}
      end

    capability_conflicts =
      for {capability, entries} <- Enum.group_by(capabilities, &elem(&1, 0)),
          length(entries) > 1 do
        {:error,
         "the capability #{inspect(capability)} is provided by " <>
           Enum.map_join(entries, " and ", &inspect(elem(&1, 1))) <>
           ". Register one of them."}
      end

    queue_conflicts ++ capability_conflicts
  end

  defp unwrap({:capability, _capability, entry}), do: unwrap(entry)
  defp unwrap(entry), do: entry

  defp missing_capabilities do
    held = held()

    for {extension, _options} <- contributors(),
        capability <- Extension.get(extension, :requires),
        capability not in held do
      {:error,
       "#{inspect(extension)} requires the capability #{inspect(capability)}, which no " <>
         "registered extension provides. Register an extension that provides it, or declare " <>
         "`capability #{inspect(capability)}` in the product's `capabilities` section."}
    end
  end

  defp stale_ash_domains do
    configured = if product(), do: Lagrange.Config.ash_domains()

    for {extension, _options} <- contributors(),
        configured != nil,
        domain <- Extension.get(extension, :ash_domains),
        domain not in configured do
      {:warn,
       "#{inspect(extension)} declares the Ash domain #{inspect(domain)}, which no " <>
         "`ash_domains` app env lists. Ash's mix tasks will not see it until it is added."}
    end
  end

  defp invalid_config_keys do
    for {extension, _options} <- contributors(),
        {app, key, schema} <- Extension.get(extension, :config_keys),
        {option, spec} <- schema,
        message =
          invalid_key(config_at(app, key, option), option, Lagrange.Product.Names.schema(spec)),
        message != nil do
      {:error, "#{inspect(extension)}: `config :#{app}, #{inspect(key)}, #{option}:` #{message}."}
    end
  end

  defp config_at(app, nil, option) do
    case Lagrange.Config.fetch_env(app, option) do
      {:ok, value} -> [{option, value}]
      :error -> []
    end
  end

  defp config_at(app, key, _option), do: Lagrange.Config.get_env(app, key, [])

  defp invalid_key(config, option, spec) do
    values = if Keyword.keyword?(config), do: Keyword.take(config, [option]), else: []

    case Spark.Options.validate(values, [{option, spec}]) do
      {:ok, _valid} -> nil
      {:error, _error} when values == [] -> "is unset"
      {:error, _error} -> "must be #{type_name(spec[:type])}"
    end
  end

  defp type_name({:list, type}), do: "a list of #{type_name(type)}"
  defp type_name(:string), do: "a string"
  defp type_name(:atom), do: "an atom"
  defp type_name(:boolean), do: "a boolean"
  defp type_name(:integer), do: "an integer"
  defp type_name(:pos_integer), do: "a positive integer"
  defp type_name(:non_neg_integer), do: "a non-negative integer"
  defp type_name(:keyword_list), do: "a keyword list"
  defp type_name(:module), do: "a module"
  defp type_name(type), do: "of type #{inspect(type)}"

  defp unrouted_sources(nil), do: :ok

  defp unrouted_sources(declaration) do
    case {declaration.sources, routers()} do
      {[], _routers} ->
        :ok

      {_sources, []} ->
        :ok

      {sources, routers} ->
        if Enum.any?(routers, &webhook_route?/1),
          do: :ok,
          else:
            {:error,
             "the inbound sources " <>
               Enum.map_join(sources, ", ", &inspect(&1.name)) <>
               " have no route: no router mounts `/webhooks/:source`. Call " <>
               "`lagrange_routes()` in the product's router."}
    end
  end

  defp routers do
    listed =
      for {app, _description, _version} <- Application.loaded_applications(),
          module <- Application.spec(app, :modules) || [],
          do: module

    loaded = for {module, _file} <- :code.all_loaded(), do: module

    for module <- Enum.uniq(listed ++ loaded),
        String.ends_with?(Atom.to_string(module), ".Router"),
        Code.ensure_loaded?(module),
        function_exported?(module, :__routes__, 0),
        do: module
  end

  defp webhook_route?(router),
    do: Enum.any?(router.__routes__(), &(&1.path == "/webhooks/:source"))

  defp read(reader) do
    fn _declaration ->
      _ = reader.()
      :ok
    end
  end

  defp load_declaration do
    case Lagrange.Config.fetch_env(:lagrange_kernel, :product) do
      :error ->
        {nil,
         [
           "`config :lagrange_kernel, product:` is unset. Set it in `config/config.exs` " <>
             "to the module that uses `Lagrange.Product`."
         ]}

      {:ok, product} ->
        if is_atom(product) and Code.ensure_loaded?(product) and
             Spark.Dsl.is?(product, Lagrange.Product) do
          {Declaration.load!(), []}
        else
          {nil,
           [
             "`config :lagrange_kernel, product:` names #{inspect(product)}, which is not a " <>
               "product declaration: no module that uses `Lagrange.Product`. Set it in " <>
               "`config/config.exs`."
           ]}
        end
    end
  end

  @doc """
  The Oban config of a product on `repo`: the kernel's and each registered
  extension's queues and crontab whose capability the product holds, the
  fair engine, pruning and rescue. `overrides` sets any key; its `queues:`
  merge into the defaults, so a product adds a queue or changes a limit, and
  its `crontab:` adds to the packages' schedules.
  """
  @spec oban_config(module(), keyword()) :: keyword()
  def oban_config(repo, overrides \\ []) do
    {queues, overrides} = Keyword.pop(overrides, :queues, [])
    {crontab, overrides} = Keyword.pop(overrides, :crontab, [])

    Keyword.merge(
      [
        repo: repo,
        engine: Lagrange.Tenancy.FairEngine,
        queues: Keyword.merge(Keyword.new(gathered(:queues)), queues),
        plugins: [
          {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 3},
          {Oban.Plugins.Lifeline, rescue_after: :timer.hours(2)},
          {Oban.Plugins.Cron, crontab: gathered(:crontab) ++ crontab}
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

  Raises when an extension's work names a queue `:oban` does not run, as a
  flow step's does (`agents/FR-494`).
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

    extension_children = gathered(:children, oban)

    [
      repo,
      {Phoenix.PubSub, name: Lagrange.Platform.Config.pubsub()},
      {Task.Supervisor, name: Lagrange.TaskSupervisor},
      {Oban, domains |> AshOban.config(oban) |> Lagrange.Platform.Drain.paused()},
      Supervisor.child_spec({Task, fn -> Lagrange.Platform.Repo.PoolSize.check(repo) end},
        id: :repo_pool_check,
        restart: :temporary
      )
    ] ++
      extension_children ++
      [
        {Lagrange.Platform.Drain, stages: fn -> gathered(:running) end},
        {AshAuthentication.Supervisor, [otp_app: :lagrange_kernel]},
        Supervisor.child_spec(
          {Task,
           fn ->
             if repo.config()[:pool] != Ecto.Adapters.SQL.Sandbox, do: warn_waiting(repo, oban)
           end},
          id: :waiting_jobs_check,
          restart: :temporary
        )
      ]
  end

  @doc false
  @spec waiting(module(), [atom()], keyword()) :: [{String.t(), pos_integer()}]
  def waiting(repo, queues, opts \\ []) do
    import Ecto.Query, only: [from: 2]

    names = Enum.map(queues, &to_string/1)

    repo.all(
      from(job in Oban.Job,
        where: job.state == "available" and job.queue not in ^names,
        group_by: job.queue,
        order_by: job.queue,
        select: {job.queue, count(job.id)}
      ),
      Keyword.put_new(opts, :prefix, "public")
    )
  end

  @doc false
  @spec warn_waiting(module(), keyword()) :: :ok
  def warn_waiting(repo, oban) do
    if is_list(oban[:queues]) do
      for {queue, count} <-
            waiting(repo, Keyword.keys(oban[:queues]), prefix: oban[:prefix] || "public") do
        Logger.warning(
          "the queue #{queue} holds #{count} available jobs and no registered extension runs it: " <>
            "they wait until its extension is registered again."
        )
      end
    end

    :ok
  rescue
    error -> Logger.warning("the waiting-jobs check failed: #{Exception.message(error)}")
  end
end
