defmodule Lagrange.Product.Info do
  @moduledoc "Reads a product declaration (`platform/FR-035`)."
  @moduledoc tier: :public

  alias Lagrange.Product.{Channel, Direction, Kind, Locale, Meter, Provider, Source, Subject}
  alias Spark.Dsl.Extension

  @doc "The product's identity: `name`, `theme`, `home` and `currency`."
  @spec identity(module()) :: %{
          name: String.t(),
          theme: atom() | nil,
          home: String.t(),
          currency: atom()
        }
  def identity(product) do
    Map.new([:name, :theme, :home, :currency], fn option ->
      {option, Extension.get_opt(product, [:identity], option)}
    end)
  end

  @doc false
  @spec names(module()) :: keyword(String.t())
  def names(product) do
    for option <- [:role, :provisioner_role, :database, :test_database],
        value = Extension.get_opt(product, [:names], option),
        do: {option, value}
  end

  @doc "The product's own notification subjects, in declaration order."
  @spec subjects(module()) :: [Subject.t()]
  def subjects(product),
    do:
      for(%Subject{} = subject <- Extension.get_entities(product, [:notifications]), do: subject)

  @doc false
  @deprecated "Use Lagrange.Product.channels(product, all: true) instead. Removed after 2027-03-09."
  @spec channels(module()) :: [Channel.t()]
  def channels(product), do: Lagrange.Product.channels(product, all: true)

  @doc "Every subject a person can be notified of: the product's, then the platform's."
  @spec subject_names(module()) :: [atom()]
  def subject_names(product),
    do: Enum.map(subjects(product), & &1.name) ++ Lagrange.Product.platform_subjects()

  @doc "The guidance kinds, in the order a person is asked."
  @spec kinds(module()) :: [Kind.t()]
  def kinds(product), do: Extension.get_entities(product, [:guidance])

  @doc "The declared languages besides English, in declaration order."
  @spec locales(module()) :: [Locale.t()]
  def locales(product), do: Extension.get_entities(product, [:locales])

  @spec meters(module()) :: [Meter.t()]
  def meters(product), do: Extension.get_entities(product, [:meters])

  @spec sources(module()) :: [Source.t()]
  def sources(product), do: Extension.get_entities(product, [:inbound])

  @doc "The product's own directions, besides the platform's `:sms` and `:mail` (`platform/FR-295`)."
  @spec directions(module()) :: [Direction.t()]
  def directions(product),
    do:
      for(
        %Direction{} = direction <- Extension.get_entities(product, [:integrations]),
        do: direction
      )

  @doc "The declared providers, stubs included, in declaration order (`platform/FR-295`)."
  @spec providers(module()) :: [Provider.t()]
  def providers(product),
    do:
      for(
        %Provider{} = provider <- Extension.get_entities(product, [:integrations]),
        do: provider
      )

  @doc false
  @spec capabilities(module()) :: [atom()]
  def capabilities(product),
    do: Enum.map(Extension.get_entities(product, [:capabilities]), & &1.name)

  @doc "The default extensions the product's `extensions` section leaves out on purpose."
  @spec left_out(module()) :: [module()]
  def left_out(product), do: Extension.get_opt(product, [:extensions], :leaves_out, [])

  @doc "The registered extensions, or `nil` when the product declares no `extensions` section."
  @spec extensions(module()) :: [Lagrange.Product.Extension.t()] | nil
  def extensions(product) do
    case Extension.get_entities(product, [:extensions]) do
      [] -> if Map.has_key?(product.spark_dsl_config(), [:extensions]), do: [], else: nil
      extensions -> extensions
    end
  end
end
