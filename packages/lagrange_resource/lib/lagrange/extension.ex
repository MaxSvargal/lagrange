defmodule Lagrange.Extension do
  @moduledoc """
  The contract a package contributes to a product through (`platform/FR-072`):
  its supervised children, job queues, scheduled jobs, routes, Ash domains,
  migrations, tenant content, capabilities, boot checks, config keys, boot
  setup, the work a drain waits for and the data stores it holds. Every callback is optional and
  defaults to empty. A product registers an extension in its declaration's
  `extensions` section; a package lists its extensions under its app env
  `lagrange_extensions`: `always:` ones run in every product unregistered,
  `default:` ones run in a product without an `extensions` section, `optional:`
  ones run only when registered. A product's `extensions` section leaves out
  the domains and gathered values of a package whose `default:` and `optional:`
  extensions it registers none of.

  A child, queue or cron entry wrapped as `{:capability, name, entry}` starts
  only when the product holds `name`: the product declares it under
  `capabilities`, or a registered extension `provides/0` it.
  """
  @moduledoc tier: :extension
  use Boundary, top_level?: true, check: [in: false, out: false]

  @type gated(entry) :: entry | {:capability, atom(), entry}
  @type check :: (-> :ok | {:warn, String.t()} | {:error, String.t()})

  @point [
    contributors: [:package, :product],
    tier: :extension,
    contract_test: LagrangeTestKit.ExtensionPointCase,
    since: "1.0"
  ]

  @doc """
  The supervised children, given `oban:`, the Oban config the product runs;
  raises when that config cannot run the extension's work.
  """
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback children(keyword()) :: [
              gated(Supervisor.child_spec() | {module(), term()} | module())
            ]
  @doc "The Oban queues and their limits."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback queues() :: [gated({atom(), pos_integer()})]
  @doc "The Oban cron entries."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback crontab() :: [gated(tuple())]
  @doc "The routes, quoted, that `LagrangeWeb.Router.lagrange_routes/0` expands in the product's router."
  @doc extension_point: [id: "web-shell/FR-410", merge: :append] ++ @point
  @callback routes() :: Macro.t() | nil
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback ash_domains() :: [module()]
  @doc "The directory holding the extension's migrations."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback migrations_path() :: Path.t() | nil
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback provides() :: [atom()]
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback requires() :: [atom()]
  @doc "Named checks the boot runs before the release starts."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback boot_checks() :: [{atom(), check()}]
  @doc """
  `{app, key, schema}`: the app-env keys the extension reads, each with a `Spark.Options`
  schema. A `nil` key means an option sits directly under `app`. An option also takes
  `variable:`, the environment variable that sets it, `required_in:`, the environments that
  fail without it, `not_in:`, the environments that leave the variable unread, `parse:`, a function from the variable's text to the value, `former:`,
  the names the variable had, where `<APP>` stands for the product's app, and `example:`, a value
  a prod config test sets the variable to (`testing/FR-1463`).
  """
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback config_keys() :: [{atom(), atom() | nil, keyword()}]
  @doc "Runs once the boot checks pass, before the product's tree starts."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback boot() :: :ok
  @doc "The ids of the runs whose stages execute on this node, which a drain waits for."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback running() :: [term()]
  @doc """
  What a product's suite takes from the extension (`testing/FR-920`, `testing/FR-922`):
  `config:`, the fakes as `{app, key, value}` rows; `reaper:` and `sweeper:`, modules with
  `reap_stale!/0` and `sweep/0`; `storage:`, the `{app, key}` whose `root` holds each
  run's own folder.
  """
  @doc extension_point: [id: "testing/FR-920", merge: :append] ++ @point
  @callback suite() :: keyword()
  @doc "The routes, quoted, that `LagrangeWeb.Router.lagrange_internal_routes/1` expands in the internal endpoint's router (`web-shell/FR-432`)."
  @doc extension_point: [id: "web-shell/FR-432", merge: :append] ++ @point
  @callback internal_routes() :: Macro.t() | nil
  @doc "`{plug, opts}` pairs `LagrangeWeb.Router.lagrange_endpoint_plugs/0` runs before the product's router (`web-shell/FR-433`)."
  @doc extension_point: [id: "web-shell/FR-433", merge: :append] ++ @point
  @callback endpoint_plugs() :: [{module(), term()}]
  @doc "`{name, fun}` steps `Lagrange.Platform.Release.setup/0` runs after the kernel's (`platform/FR-224`)."
  @doc extension_point: [id: "platform/FR-224", merge: :append] ++ @point
  @callback setup_steps() :: [{String.t(), (-> term())}]
  @doc "`{name, {module, function}, summary}` commands `mix lagrange.op` and `Lagrange.Platform.Release.op/2` run (`platform/FR-225`)."
  @doc extension_point: [id: "platform/FR-225", merge: :append] ++ @point
  @callback operator_commands() :: [{String.t(), {module(), atom()}, String.t()}]
  @doc "`{name, fun(repo, opts)}` rewrites the rehearsal export runs on its copy, in order (`platform/FR-229`)."
  @doc extension_point: [id: "platform/FR-229", merge: :append] ++ @point
  @callback rehearsal_rewrites() :: [{String.t(), (module(), keyword() -> term())}]
  @doc "The identifiers of the data stores the extension holds, which `Lagrange.Hosting.ReapStorage` never reclaims."
  @doc extension_point: [id: "platform/FR-072", merge: :append] ++ @point
  @callback data_store_claims() :: [String.t()]
  @doc "Former worker names mapped to the extension's own current modules (`platform/FR-230`)."
  @doc extension_point: [id: "platform/FR-230", merge: :merge] ++ @point
  @callback renamed_workers() :: %{String.t() => module()}

  @optional_callbacks children: 1,
                      queues: 0,
                      crontab: 0,
                      routes: 0,
                      ash_domains: 0,
                      migrations_path: 0,
                      provides: 0,
                      requires: 0,
                      boot_checks: 0,
                      config_keys: 0,
                      boot: 0,
                      running: 0,
                      suite: 0,
                      internal_routes: 0,
                      endpoint_plugs: 0,
                      setup_steps: 0,
                      operator_commands: 0,
                      rehearsal_rewrites: 0,
                      renamed_workers: 0,
                      data_store_claims: 0

  @empty %{
    routes: nil,
    internal_routes: nil,
    migrations_path: nil,
    boot: :ok,
    renamed_workers: %{}
  }

  @contract_version "1.0"

  @doc """
  The extension contract's `MAJOR.MINOR` version (`platform/FR-269`): a new
  point raises the minor, a removed or changed one the major.
  """
  @spec contract_version() :: String.t()
  def contract_version, do: @contract_version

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
