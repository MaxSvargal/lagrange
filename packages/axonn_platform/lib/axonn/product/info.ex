defmodule Axonn.Product.Info do
  @moduledoc "Reads a product declaration (`platform/FR-035`)."

  alias Axonn.Product.{Channel, Kind, Meter, Source, Subject}
  alias Spark.Dsl.Extension

  @doc "The product's identity: `name`, `theme`, `currency` and `payments`."
  @spec identity(module()) :: %{
          name: String.t(),
          theme: atom() | nil,
          currency: atom(),
          payments: module() | nil
        }
  def identity(product) do
    Map.new([:name, :theme, :currency, :payments], fn option ->
      {option, Extension.get_opt(product, [:identity], option)}
    end)
  end

  @doc "The product's own notification subjects, in declaration order."
  @spec subjects(module()) :: [Subject.t()]
  def subjects(product),
    do: for(%Subject{} = subject <- Extension.get_entities(product, [:notifications]), do: subject)

  @doc "The channels notifications leave through, in declaration order."
  @spec channels(module()) :: [Channel.t()]
  def channels(product),
    do: for(%Channel{} = channel <- Extension.get_entities(product, [:notifications]), do: channel)

  @doc "Every subject a person can be notified of: the product's, then the platform's."
  @spec subject_names(module()) :: [atom()]
  def subject_names(product),
    do: Enum.map(subjects(product), & &1.name) ++ Axonn.Product.platform_subjects()

  @doc "The guidance kinds, in the order a person is asked."
  @spec kinds(module()) :: [Kind.t()]
  def kinds(product), do: Extension.get_entities(product, [:guidance])

  @spec meters(module()) :: [Meter.t()]
  def meters(product), do: Extension.get_entities(product, [:meters])

  @spec sources(module()) :: [Source.t()]
  def sources(product), do: Extension.get_entities(product, [:inbound])

  @doc "The names of the capabilities the product owns."
  @spec capabilities(module()) :: [atom()]
  def capabilities(product),
    do: Enum.map(Extension.get_entities(product, [:capabilities]), & &1.name)
end
