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
  @reads [:variable, :required_in, :not_in, :parse, :former, :example]
  @placeholder Base.encode64(<<0::384>>)

  @typedoc "Where a setting lives. A `nil` key is the option directly under the app."
  @type setting :: {app :: atom(), key :: atom() | nil, option :: atom()}

  @typedoc "One setting. A row with no `variable` holds a default no environment changes."
  @type row :: %{
          setting: setting(),
          variable: String.t() | nil,
          required_in: [atom()],
          not_in: [atom()],
          default: term(),
          parse: (String.t() -> term()) | nil,
          former: [String.t()],
          example: String.t() | nil
        }

  @typedoc "One variable a product's host playbook writes (`deployment/FR-122`)."
  @type variable :: %{variable: String.t(), required: boolean(), former: [String.t()]}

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

  @doc false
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

  @doc false
  @spec app(module()) :: atom()
  def app(product), do: Spark.Dsl.Extension.get_persisted(product, :product_app)

  @doc false
  @spec rows(module()) :: [row()]
  def rows(product) do
    prefix = product |> app() |> to_string() |> String.upcase()

    for extension <- PlatformApplication.contributors(product),
        {app, key, schema} <- Lagrange.Extension.get(extension, :config_keys),
        {option, spec} <- schema do
      %{
        setting: {app, key, option},
        variable: spec[:variable],
        required_in: Keyword.get(spec, :required_in, []),
        not_in: Keyword.get(spec, :not_in, []),
        default: spec[:default],
        parse: spec[:parse],
        former: Enum.map(Keyword.get(spec, :former, []), &String.replace(&1, "<APP>", prefix)),
        example: spec[:example]
      }
    end
  end

  @doc "What `product`'s host environment holds: each variable production reads, once."
  @spec variables(module()) :: [variable()]
  def variables(product) do
    product
    |> rows()
    |> Enum.filter(&(&1.variable && :prod not in &1.not_in))
    |> Enum.group_by(& &1.variable)
    |> Enum.sort()
    |> Enum.map(fn {variable, rows} ->
      %{
        variable: variable,
        required: Enum.any?(rows, &(:prod in &1.required_in)),
        former: rows |> Enum.flat_map(& &1.former) |> Enum.uniq()
      }
    end)
  end

  @doc """
  `product`'s `.env.example` (`deployment/FR-283`): each variable production reads, one
  `NAME=` line under a comment naming the first extension that declares it, with
  `# required in prod` above the required ones.
  """
  @spec env_example(module()) :: String.t()
  def env_example(product) do
    {sections, _seen} =
      Enum.map_reduce(PlatformApplication.contributors(product), MapSet.new(), fn extension,
                                                                                  seen ->
        declared =
          for {_app, _key, schema} <- Lagrange.Extension.get(extension, :config_keys),
              {_option, spec} <- schema,
              variable = spec[:variable],
              :prod not in Keyword.get(spec, :not_in, []),
              not MapSet.member?(seen, variable),
              do: {variable, :prod in Keyword.get(spec, :required_in, [])}

        lines =
          declared
          |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
          |> Enum.sort()
          |> Enum.map_join(fn {variable, required} ->
            if Enum.any?(required),
              do: "# required in prod\n#{variable}=\n",
              else: "#{variable}=\n"
          end)

        section = if lines == "", do: "", else: "\n# #{inspect(extension)}\n" <> lines
        {section, MapSet.union(seen, MapSet.new(declared, &elem(&1, 0)))}
      end)

    "# Written by `mix host.env.example` from the name table; do not edit.\n" <>
      Enum.join(sections)
  end

  @doc """
  Each variable a registered row of `product` requires in `env` with no default, mapped to
  the row's `example:`, else a 64-character placeholder (`testing/FR-1463`). A prod config
  test hands it to `LagrangeTestKit.Env.with_env/1`.
  """
  @spec example_env(module(), atom()) :: %{String.t() => String.t()}
  def example_env(product, env) do
    product
    |> rows()
    |> Enum.filter(&(&1.variable && env in &1.required_in && env not in &1.not_in))
    |> Enum.filter(&is_nil(&1.default))
    |> Enum.group_by(& &1.variable, & &1.example)
    |> Map.new(fn {variable, examples} ->
      {variable, Enum.find(examples, @placeholder, &is_binary/1)}
    end)
  end

  @doc false
  @spec schema(keyword()) :: keyword()
  def schema(spec), do: Keyword.drop(spec, @reads)
end
