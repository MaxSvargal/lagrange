defmodule Lagrange.Config do
  @moduledoc """
  The application environment as the platform reads it (`testing/FR-025`).
  Compiled for `:test`, a value a test set with the test kit's `with_config/2` is
  read first, through `LagrangeTestKit.Config`, from the calling process or a
  process along its owner chain, then from the `async: false` test that set it; compiled for
  any other environment, these are `Application.get_env/3`, `fetch_env/2` and
  `fetch_env!/2`.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    @doc "The value of `key` under `app`, or `default`."
    @spec get_env(atom(), term(), term()) :: term()
    def get_env(app, key, default \\ nil) do
      case override(app, key) do
        {:ok, value} -> value
        :unset -> default
        :error -> Application.get_env(app, key, default)
      end
    end

    @doc "`{:ok, value}` of `key` under `app`, or `:error`."
    @spec fetch_env(atom(), term()) :: {:ok, term()} | :error
    def fetch_env(app, key) do
      case override(app, key) do
        {:ok, _} = found -> found
        :unset -> :error
        :error -> Application.fetch_env(app, key)
      end
    end

    @doc "The value of `key` under `app`; raises when it is not set."
    @spec fetch_env!(atom(), term()) :: term()
    def fetch_env!(app, key) do
      case override(app, key) do
        {:ok, value} ->
          value

        :unset ->
          raise ArgumentError, "#{inspect(key)} under #{inspect(app)} is unset for this test"

        :error ->
          Application.fetch_env!(app, key)
      end
    end

    defp override(app, key), do: LagrangeTestKit.Config.override(app, key)
  else
    @doc "The value of `key` under `app`, or `default`."
    @spec get_env(atom(), term(), term()) :: term()
    defdelegate get_env(app, key, default \\ nil), to: Application

    @doc "`{:ok, value}` of `key` under `app`, or `:error`."
    @spec fetch_env(atom(), term()) :: {:ok, term()} | :error
    defdelegate fetch_env(app, key), to: Application

    @doc "The value of `key` under `app`; raises when it is not set."
    @spec fetch_env!(atom(), term()) :: term()
    defdelegate fetch_env!(app, key), to: Application
  end

  @doc """
  The OTP application of the running product, `config :lagrange_platform, :product`;
  `nil` for a product module no application holds, such as a test's.
  """
  @spec product_app() :: atom() | nil
  def product_app, do: :lagrange_platform |> fetch_env!(:product) |> Application.get_application()

  @doc """
  The name a person reads for the product (`platform/FR-069`): `product_name:`
  under `config :lagrange_platform, Lagrange.Platform` when set, else the
  configured product's declared identity name.
  """
  @spec product_name() :: String.t()
  def product_name do
    :lagrange_platform
    |> get_env(Lagrange.Platform, [])
    |> Keyword.get_lazy(:product_name, fn ->
      :lagrange_platform
      |> fetch_env!(:product)
      |> Spark.Dsl.Extension.get_opt([:identity], :name)
    end)
  end

  @doc """
  The Ash domains the running product holds: `ash_domains(product_app())`, or
  every loaded application's when no application holds the product.
  """
  @spec ash_domains() :: [module()]
  def ash_domains do
    case product_app() do
      nil ->
        Application.loaded_applications()
        |> Enum.flat_map(&ash_domains(elem(&1, 0)))
        |> Enum.uniq()

      app ->
        ash_domains(app)
    end
  end

  @doc "The Ash domains `app` and every application it depends on name in their `ash_domains`."
  @spec ash_domains(atom()) :: [module()]
  def ash_domains(app) do
    app
    |> with_dependencies([])
    |> Enum.reverse()
    |> Enum.flat_map(&get_env(&1, :ash_domains, []))
    |> Enum.uniq()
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
