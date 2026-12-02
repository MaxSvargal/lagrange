defmodule Lagrange.Platform.Application do
  @moduledoc """
  What every product runs at boot and the processes it starts, in order
  (`platform/FR-052`): the kernel, then each registered extension
  (`platform/FR-072`).
  """
  @moduledoc tier: :public

  use Lagrange.Boundary,
    top_level?: true,
    deps: [
      Lagrange.Accounts,
      Lagrange.Mailer,
      Lagrange.Metering,
      Lagrange.Platform.Config,
      Lagrange.Product
    ],
    dirty_xrefs: [Lagrange.Mailer.Identity, Lagrange.Product.NamedModules]

  alias Lagrange.Extension
  alias Lagrange.Product.{Declaration, Info}
  alias Lagrange.Resource.Invariants.Invariant

  require Logger

  @doc "The extensions a product without an `extensions` section runs: the installed packages' `default:` ones."
  @spec default_extensions() :: [module()]
  def default_extensions, do: Lagrange.Platform.Config.installed_extensions(:default)

  @doc false
  @spec extensions() :: [{module(), keyword()}]
  def extensions, do: extensions(product())

  @doc false
  @spec extensions(module() | nil) :: [{module(), keyword()}]
  def extensions(product) do
    case product && Info.extensions(product) do
      nil -> Enum.map(default_extensions(), &{&1, []})
      registered -> Enum.map(registered, &{&1.module, &1.options})
    end
  end

  @doc false
  @spec contributors(module() | nil) :: [module()]
  def contributors(product), do: Enum.map(running(product), &elem(&1, 0))

  defp contributors, do: running(product())

  defp running(product) do
    kernel = Lagrange.Platform.Config.installed_extensions(:always) ++ [Lagrange.Platform.Kernel]
    Enum.map(kernel, &{&1, []}) ++ extensions(product)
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

  @doc false
  @spec gathered(atom()) :: [term()]
  def gathered(callback), do: Enum.flat_map(by_extension(callback, []), &elem(&1, 1))

  @doc false
  @spec children(keyword()) :: [{module(), [term(), ...]}]
  def children(oban) do
    for {extension, [_child | _] = children} <- by_extension(:children, oban),
        do: {extension, children}
  end

  defp by_extension(callback, oban) do
    held = held()

    for {extension, options} <- contributors() do
      entries =
        for entry <- Extension.get(extension, callback, arguments(callback, options, oban)),
            entry = held_entry(entry, held),
            entry != nil,
            do: entry

      {extension, entries}
    end
  end

  defp arguments(:children, options, oban), do: [Keyword.put(options, :oban, oban)]
  defp arguments(_callback, _options, _oban), do: []

  defp held_entry({:capability, capability, entry}, held),
    do: if(capability in held, do: entry)

  defp held_entry(entry, _held), do: entry

  @type outcome :: :ok | {:warn, String.t()} | {:error, String.t()}
  @type check :: (Declaration.t() | nil -> outcome | [outcome])
  @type result :: %{check: String.t(), status: :ok | :warn | :fail | :skip, fix: String.t() | nil}

  @doc false
  @deprecated "Use Lagrange.Platform.verify/0 instead"
  @spec verify!() :: :ok
  def verify!, do: check_boot!()

  @doc false
  @spec check_boot!() :: :ok
  def check_boot! do
    :ok = adopt_defaults()
    :ok = check!(checks())

    Enum.each(contributors(), fn {extension, _options} ->
      :ok = Extension.get(extension, :boot)
    end)
  end

  @doc false
  @spec verify() :: [String.t()]
  def verify do
    :ok = adopt_defaults()
    results = run(checks(), [])
    for %{status: :warn, fix: message} <- results, do: Logger.warning(message)

    case for(%{status: :fail, fix: message} <- results, do: message) do
      [] -> Enum.flat_map(contributors(), fn {extension, _options} -> boot(extension) end)
      failures -> failures
    end
  end

  defp boot(extension) do
    case Extension.get(extension, :boot) do
      :ok -> []
      other -> ["#{inspect(extension)} boot returned #{inspect(other)}"]
    end
  rescue
    error -> ["#{inspect(extension)} boot raised: #{Exception.message(error)}"]
  end

  defp adopt_defaults do
    _ = Lagrange.Platform.Config.adopt_platform_keys()

    for {extension, _options} <- contributors(),
        {app, key, schema} <- Extension.get(extension, :config_keys),
        key != nil,
        {option, spec} <- schema,
        Keyword.has_key?(spec, :default) do
      held = Application.get_env(app, key, [])
      Application.put_env(app, key, Keyword.put_new(held, option, spec[:default]))
    end

    :ok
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
  def diagnose(skip \\ []) do
    :ok = adopt_defaults()
    run(checks(), skip)
  end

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
      invariant_sink: fn _declaration -> missing_sink() end,
      inbound_routes: &unrouted_sources/1,
      moved_keys: fn _declaration -> moved_keys() end,
      former_names: fn _declaration -> former_names() end
    ] ++ extension_checks()
  end

  defp former_names do
    held =
      for %{variable: variable, former: former} <- product_variables(),
          name <- former,
          Lagrange.Env.get(name) not in [nil, ""],
          do: "#{name} is a former name; set #{variable}"

    if held == [], do: :ok, else: {:warn, Enum.join(held, ". ") <> "."}
  end

  defp product_variables do
    case product() do
      nil -> []
      product -> Lagrange.Product.Names.variables(product)
    end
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

  defp missing_sink do
    reporting =
      for domain <- Lagrange.Config.ash_domains(),
          resource <- Ash.Domain.Info.resources(domain),
          invariant <- Lagrange.Resource.Invariants.Info.invariants(resource),
          Invariant.reports?(invariant),
          do: Invariant.subject(invariant)

    if reporting == [] or Lagrange.Resource.Invariants.Sink.configured() != nil do
      :ok
    else
      {:error,
       "the invariants " <>
         Enum.join(reporting, ", ") <>
         " can report and no sink is configured: set " <>
         "`config :lagrange_resource, Lagrange.Resource.Invariants, sink:` to a module " <>
         "implementing Lagrange.Resource.Invariants.Sink."}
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

  defp type_name({:or, [type | _resolved_later]}), do: type_name(type)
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
