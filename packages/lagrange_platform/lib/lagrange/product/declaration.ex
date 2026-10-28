defmodule Lagrange.Product.Declaration do
  @moduledoc """
  The release's product declaration, read once at boot from the module
  `config :lagrange_platform, product:` names and held in `:persistent_term`
  (`platform/FR-035/S4`). Platform services read it here, never by naming
  the product.
  """

  alias Lagrange.Product.Info

  @key {__MODULE__, :declaration}

  @type t :: %{
          product: module(),
          identity: map(),
          subjects: [Lagrange.Product.Subject.t()],
          subject_names: [atom()],
          channels: [Lagrange.Product.Channel.t()],
          kinds: [atom()],
          meters: [Lagrange.Product.Meter.t()],
          sources: [Lagrange.Product.Source.t()],
          capabilities: [atom()],
          extensions: [Lagrange.Product.Extension.t()] | nil
        }

  @doc "Reads the configured product's declaration and caches it."
  @spec load!() :: t()
  def load! do
    product = Lagrange.Config.fetch_env!(:lagrange_platform, :product)

    declaration = %{
      product: product,
      identity: Info.identity(product),
      subjects: Info.subjects(product),
      subject_names: Info.subject_names(product),
      channels: Enum.filter(Info.channels(product), &available?/1),
      kinds: Enum.map(Info.kinds(product), & &1.name),
      meters: Info.meters(product),
      sources: Info.sources(product),
      capabilities: Info.capabilities(product),
      extensions: Info.extensions(product)
    }

    :persistent_term.put(@key, declaration)
    declaration
  end

  @doc "The cached declaration, loading it on first use."
  @spec get() :: t()
  def get do
    case :persistent_term.get(@key, nil) do
      nil -> load!()
      declaration -> declaration
    end
  end

  @spec identity() :: map()
  def identity, do: get().identity

  @doc "Every subject a person can be notified of: the product's, then the platform's."
  @spec subject_names() :: [atom()]
  def subject_names, do: get().subject_names

  @spec subjects() :: [Lagrange.Product.Subject.t()]
  def subjects, do: get().subjects

  @doc "The module that sends `subject`, or `nil` when the product declares none."
  @spec sender(atom()) :: module() | nil
  def sender(subject), do: Enum.find_value(subjects(), &(&1.name == subject && &1.sender))

  @doc false
  @spec default?(atom()) :: boolean()
  def default?(:payment_due), do: true
  def default?(subject), do: Enum.any?(subjects(), &(&1.name == subject && &1.default))

  @doc "The subjects linking a messenger chat switches on there (`accounts/FR-045`)."
  @spec urgent_subjects() :: [atom()]
  def urgent_subjects, do: for(%{urgent?: true, name: name} <- subjects(), do: name)

  @doc false
  @spec adapter(atom()) :: module() | nil
  def adapter(channel), do: Enum.find_value(get().channels, &(&1.name == channel && &1.adapter))

  @doc """
  The channels a preference may name: email, and each declared channel whose
  adapter is available in this release.
  """
  @spec channel_names() :: [atom()]
  def channel_names, do: Enum.uniq([:email | Enum.map(get().channels, & &1.name)])

  defp available?(%{adapter: adapter}) do
    Code.ensure_loaded(adapter)
    not function_exported?(adapter, :available?, 0) or adapter.available?()
  end

  @doc "The guidance kinds, in the order a person is asked."
  @spec kinds() :: [atom()]
  def kinds, do: get().kinds

  @spec meters() :: [Lagrange.Product.Meter.t()]
  def meters, do: get().meters

  @doc "The declared inbound sources as `%{key => [module: verifier]}`."
  @spec sources() :: %{String.t() => keyword()}
  def sources, do: Map.new(get().sources, &{Atom.to_string(&1.name), [module: &1.verifier]})

  @doc "The capabilities the product owns, whose processes, queues and routes the release holds."
  @spec capabilities() :: [atom()]
  def capabilities, do: get().capabilities

  @doc "The registered extensions, or `nil` when the product declares no `extensions` section."
  @spec extensions() :: [Lagrange.Product.Extension.t()] | nil
  def extensions, do: get().extensions
end
