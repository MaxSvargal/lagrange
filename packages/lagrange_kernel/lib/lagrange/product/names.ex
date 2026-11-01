defmodule Lagrange.Product.Names do
  @moduledoc """
  The one table of what a product connects with (`platform/FR-084`). Its database roles and
  database names derive from the product's app name, and a departure is declared in the
  product's `names` section. Its rows are the settings `Lagrange.Extension.config_keys/0`
  declares: the kernel's, each always-on package's, and each registered extension's, so a row
  exists only in a product that registers its owner.
  """
  @moduledoc tier: :extension

  alias Lagrange.Platform.Application, as: PlatformApplication
  alias Lagrange.Product.Info

  @provisioner_role "lagrange_provisioner"
  @reads [:variable, :required_in, :parse]

  @typedoc "Where a setting lives. A `nil` key is the option directly under the app."
  @type setting :: {app :: atom(), key :: atom() | nil, option :: atom()}

  @typedoc "One setting. A row with no `variable` holds a default no environment changes."
  @type row :: %{
          setting: setting(),
          variable: String.t() | nil,
          required_in: [atom()],
          default: term(),
          parse: (String.t() -> term()) | nil
        }

  @type names :: %{
          app: atom(),
          role: String.t(),
          provisioner_role: String.t(),
          database: String.t(),
          test_database: String.t()
        }

  @type t :: %{
          app: atom(),
          role: String.t(),
          provisioner_role: String.t(),
          database: String.t(),
          test_database: String.t(),
          rows: [row()]
        }

  @doc "The names an app derives, each option of `overrides` taking its place."
  @spec derive(atom(), keyword()) :: names()
  def derive(app, overrides \\ []) do
    %{
      app: app,
      role: "#{app}_app",
      provisioner_role: @provisioner_role,
      database: "#{app}_prod",
      test_database: "#{app}_test"
    }
    |> Map.merge(Map.new(overrides))
  end

  @doc "The table of `product`: its names and every row its extensions contribute."
  @spec table(module()) :: t()
  def table(product) do
    product
    |> app()
    |> derive(Info.names(product))
    |> Map.put(:rows, rows(product))
  end

  @doc "The application that defines `product`."
  @spec app(module()) :: atom()
  def app(product), do: Spark.Dsl.Extension.get_persisted(product, :product_app)

  @doc "Each option of a `config_keys/0` schema as the row it is read by."
  @spec rows(module()) :: [row()]
  def rows(product) do
    for extension <- PlatformApplication.contributors(product),
        {app, key, schema} <- Lagrange.Extension.get(extension, :config_keys),
        {option, spec} <- schema do
      %{
        setting: {app, key, option},
        variable: spec[:variable],
        required_in: Keyword.get(spec, :required_in, []),
        default: spec[:default],
        parse: spec[:parse]
      }
    end
  end

  @doc "A `config_keys/0` option as `Spark.Options` validates it, the table's own keys dropped."
  @spec schema(keyword()) :: keyword()
  def schema(spec), do: Keyword.drop(spec, @reads)
end
