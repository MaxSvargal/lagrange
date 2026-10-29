defmodule Lagrange.Extension do
  @moduledoc """
  The contract a package contributes to a product through (`platform/FR-072`):
  its supervised children, job queues, scheduled jobs, routes, Ash domains,
  migrations, tenant content, capabilities, boot checks and config keys.
  Every callback is optional and defaults to empty. A product registers an
  extension in its declaration's `extensions` section.

  A child, queue or cron entry wrapped as `{:capability, name, entry}` starts
  only when the product holds `name`: the product declares it under
  `capabilities`, or a registered extension `provides/0` it.
  """
  use Boundary, top_level?: true, check: [in: false, out: false]

  @type gated(entry) :: entry | {:capability, atom(), entry}
  @type check :: (-> :ok | {:warn, String.t()} | {:error, String.t()})

  @doc "The supervised children, given the options the product registered the extension with."
  @callback children(keyword()) :: [
              gated(Supervisor.child_spec() | {module(), term()} | module())
            ]
  @doc "The Oban queues and their limits."
  @callback queues() :: [gated({atom(), pos_integer()})]
  @doc "The Oban cron entries."
  @callback crontab() :: [gated(tuple())]
  @doc "The routes, quoted, that `LagrangeWeb.Shell.Router.lagrange_routes/0` expands in the product's router."
  @callback routes() :: Macro.t() | nil
  @callback ash_domains() :: [module()]
  @doc "The directory holding the extension's migrations."
  @callback migrations_path() :: Path.t() | nil
  @doc "The Ash domains whose resources hold tenant content."
  @callback tenant_content() :: [module()]
  @callback provides() :: [atom()]
  @callback requires() :: [atom()]
  @doc "Named checks the boot runs before the release starts."
  @callback boot_checks() :: [{atom(), check()}]
  @doc "`{app, key, schema}`: the app-env keys the extension reads, each with a `Spark.Options` schema."
  @callback config_keys() :: [{atom(), atom(), keyword()}]

  @optional_callbacks children: 1,
                      queues: 0,
                      crontab: 0,
                      routes: 0,
                      ash_domains: 0,
                      migrations_path: 0,
                      tenant_content: 0,
                      provides: 0,
                      requires: 0,
                      boot_checks: 0,
                      config_keys: 0

  @empty %{routes: nil, migrations_path: nil}

  @doc "What `extension` returns from `callback`, or the callback's empty default when it does not define it."
  @spec get(module(), atom(), list()) :: term()
  def get(extension, callback, args \\ []) do
    Code.ensure_loaded(extension)

    if function_exported?(extension, callback, length(args)),
      do: apply(extension, callback, args),
      else: Map.get(@empty, callback, [])
  end

  @doc "Whether `module` implements this contract."
  @spec extension?(module()) :: boolean()
  def extension?(module) do
    match?({:module, _}, Code.ensure_compiled(module)) and
      __MODULE__ in List.flatten(Keyword.get_values(module.module_info(:attributes), :behaviour))
  end
end
