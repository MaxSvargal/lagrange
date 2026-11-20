defmodule Lagrange.Config do
  @moduledoc """
  The application environment as the platform reads it (`testing/FR-025`).
  Compiled for `:test`, a value a test set with the test kit's `with_config/2` is
  read first, through `LagrangeTestKit.Config`, from the calling process or a
  process along its owner chain, then from the `async: false` test that set it; compiled for
  any other environment, the application environment alone. A `:lagrange_kernel` key
  falls back to the same key under `:lagrange_platform` for one pin.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    defp lookup(app, key) do
      case LagrangeTestKit.Config.override(app, key) do
        :error -> Application.fetch_env(app, key)
        :unset -> :error
        found -> found
      end
    end
  else
    defp lookup(app, key), do: Application.fetch_env(app, key)
  end

  @doc "The value of `key` under `app`, or `default`."
  @spec get_env(atom(), term(), term()) :: term()
  def get_env(app, key, default \\ nil) do
    case fetch_env(app, key) do
      {:ok, value} -> value
      :error -> default
    end
  end

  @doc "`{:ok, value}` of `key` under `app`, or `:error`."
  @spec fetch_env(atom(), term()) :: {:ok, term()} | :error
  def fetch_env(app, key) do
    found = lookup(app, key)
    if app == :lagrange_kernel, do: platform_fallback(found, key), else: found
  end

  @doc "The value of `key` under `app`; raises when it is not set."
  @spec fetch_env!(atom(), term()) :: term()
  def fetch_env!(app, key) do
    case fetch_env(app, key) do
      {:ok, value} -> value
      :error -> raise ArgumentError, "#{inspect(key)} under #{inspect(app)} is not set"
    end
  end

  defp platform_fallback(found, key) do
    case {found, lookup(:lagrange_platform, key)} do
      {{:ok, new}, {:ok, old}} -> {:ok, merge(old, new)}
      {{:ok, _new} = found, _old} -> found
      {:error, {:ok, _old} = old} -> old
      {:error, _old} -> :error
    end
  end

  defp merge(old, new) do
    if Keyword.keyword?(new) and Keyword.keyword?(old), do: Keyword.merge(old, new), else: new
  end

  @doc """
  `key` under `app`, a package split out of `lagrange_platform`, falling back
  to `key` under `:lagrange_platform` for one pin. Two keyword lists merge,
  `app`'s options winning.
  """
  @doc deprecated: "Read `config app, key` directly. Removed after 2026-12-31."
  @spec moved_env(atom(), term(), term()) :: term()
  def moved_env(app, key, default \\ nil) do
    case {fetch_env(app, key), fetch_env(:lagrange_platform, key)} do
      {{:ok, new}, {:ok, old}} -> merge(old, new)
      {{:ok, new}, :error} -> new
      {:error, {:ok, old}} -> old
      {:error, :error} -> default
    end
  end

  @doc """
  A boot check, named by `checks`' atom, per key set under `:lagrange_platform`,
  warning that it moved to `app`.
  """
  @doc deprecated: "Drop the boot check. Removed after 2026-12-31."
  @spec moved_key_checks(atom(), keyword(term())) :: [{atom(), (-> :ok | {:warn, String.t()})}]
  def moved_key_checks(app, checks) do
    for {name, key} <- checks do
      {name,
       fn ->
         case fetch_env(:lagrange_platform, key) do
           {:ok, _} ->
             {:warn,
              "`config :lagrange_platform, #{inspect(key)}` is read for one more pin: " <>
                "move it to `config #{inspect(app)}, #{inspect(key)}`."}

           :error ->
             :ok
         end
       end}
    end
  end

  @doc """
  The OTP application of the running product, `config :lagrange_kernel, :product`;
  `nil` for a product module no application holds, such as a test's.
  """
  @spec product_app() :: atom() | nil
  def product_app, do: :lagrange_kernel |> fetch_env!(:product) |> Application.get_application()

  @doc """
  The name a person reads for the product (`platform/FR-103`): the configured
  product's declared identity name.
  """
  @spec product_name() :: String.t()
  def product_name,
    do: Spark.Dsl.Extension.get_opt(fetch_env!(:lagrange_kernel, :product), [:identity], :name)

  @doc "English, then the languages the configured product declares (`accounts/FR-010`)."
  @spec locales() :: [atom()]
  def locales, do: [:en | Enum.map(declared_locales(), & &1.code)]

  @doc """
  A language's name, `:name` in itself or `:english`, as the configured
  product declares it; `"English"` for English, `nil` for an undeclared one.
  """
  @spec locale_name(atom() | String.t() | nil, :name | :english) :: String.t() | nil
  def locale_name(locale, _which) when locale in [:en, "en"], do: "English"

  def locale_name(locale, which) when which in [:name, :english] do
    text = to_string(locale)

    Enum.find_value(
      declared_locales(),
      &(Atom.to_string(&1.code) == text && Map.fetch!(&1, which))
    )
  end

  defp declared_locales do
    case get_env(:lagrange_kernel, :product) do
      nil -> []
      product -> Spark.Dsl.Extension.get_entities(product, [:locales])
    end
  end

  @doc """
  One option of the configured product's definition (`platform/FR-102`), `nil` when no
  product is configured or the definition does not state it.
  """
  @spec product_fact([atom()], atom()) :: term()
  def product_fact(section, option) do
    case get_env(:lagrange_kernel, :product) do
      nil -> nil
      product -> Spark.Dsl.Extension.get_opt(product, section, option)
    end
  end

  @doc """
  `product_name/0` as one lowercase token, the name a person, a model or a host
  sees where the platform needs one (`platform/FR-083`): lowercased, keeping
  letters and digits. Ansible's `lagrange_product` holds the same value on a
  host. `lagrange` when no product is configured or its name leaves nothing.
  """
  @spec product_slug() :: String.t()
  def product_slug do
    product = get_env(:lagrange_kernel, :product)
    # Keyed by what it derives from, since a test configures per process.
    key = {__MODULE__, :product_slug, product}

    case :persistent_term.get(key, nil) do
      nil ->
        slug = if product, do: slug(product_name()), else: slug("")
        :persistent_term.put(key, slug)
        slug

      slug ->
        slug
    end
  end

  defp slug(name) do
    case name |> String.downcase() |> String.replace(~r/[^a-z0-9]/, "") do
      "" -> "lagrange"
      slug -> slug
    end
  end

  @doc """
  A module the resource kernel reaches a package above it through: `key` under
  `app` when set, else the default `:lagrange_kernel`'s app env holds. Raises
  when neither is set.
  """
  @spec seam!(atom(), atom()) :: term()
  def seam!(app, key) do
    case fetch_env(app, key) do
      {:ok, value} -> value
      :error -> fetch_env!(:lagrange_kernel, key)
    end
  end

  @doc """
  The Ash domains the running product holds: those of every loaded application
  built on `product_app()`, itself included, or of every loaded application
  when no application holds the product, less those of a package whose
  extensions the product does not run.
  """
  @spec ash_domains() :: [module()]
  def ash_domains do
    :ash_domains
    |> gathered()
    |> Enum.uniq()
  end

  @doc """
  The Ash domains `app` and every application it depends on name in their
  `ash_domains`, by the same narrowing as `ash_domains/0`.
  """
  @spec ash_domains(atom()) :: [module()]
  def ash_domains(app) do
    registered = registered_extensions()

    app
    |> with_dependencies([])
    |> Enum.reverse()
    |> Enum.filter(&participating?(&1, registered))
    |> Enum.flat_map(&get_env(&1, :ash_domains, []))
    |> Enum.uniq()
  end

  @doc """
  What each application of the running product names under `key`, one after
  the other, the applications in alphabetical order: the applications
  `ash_domains/0` reads, by the same narrowing.
  """
  @spec gathered(atom()) :: [term()]
  def gathered(key) do
    registered = registered_extensions()

    product_apps()
    |> Enum.filter(&participating?(&1, registered))
    |> Enum.flat_map(&get_env(&1, key, []))
  end

  defp product_apps do
    loaded = Enum.map(Application.loaded_applications(), &elem(&1, 0))

    case get_env(:lagrange_kernel, :product) |> application_of() do
      nil -> loaded
      app -> [app | Enum.filter(loaded, &(app in with_dependencies(&1, [])))]
    end
    |> Enum.flat_map(&with_dependencies(&1, []))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp application_of(nil), do: nil
  defp application_of(product), do: Application.get_application(product)

  # An application stays out when it lists extensions a product chooses and the
  # product registers none of them. With no `extensions` section, `nil` here, a
  # product registers the `default:` ones, as `Lagrange.Platform.Application` runs them.
  defp participating?(app, registered) do
    listed = get_env(app, :lagrange_extensions, [])
    default = Keyword.get(listed, :default, [])

    case default ++ Keyword.get(listed, :optional, []) do
      [] ->
        true

      chosen ->
        Keyword.has_key?(listed, :always) or Enum.any?(chosen, &(&1 in (registered || default)))
    end
  end

  defp registered_extensions do
    product = get_env(:lagrange_kernel, :product)

    if product && declares_extensions?(product) do
      product |> Spark.Dsl.Extension.get_entities([:extensions]) |> Enum.map(& &1.module)
    end
  end

  defp declares_extensions?(product) do
    Code.ensure_loaded?(product) and function_exported?(product, :spark_dsl_config, 0) and
      Map.has_key?(product.spark_dsl_config(), [:extensions])
  end

  defp with_dependencies(app, seen) do
    if app in seen do
      seen
    else
      [:applications, :included_applications]
      |> Enum.flat_map(&List.wrap(Application.spec(app, &1)))
      |> Enum.reduce([app | seen], &with_dependencies/2)
    end
  end
end
