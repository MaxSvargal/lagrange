defmodule Lagrange.Product.Declaration do
  @moduledoc """
  The release's product declaration, read once at boot from the module
  `config :lagrange_kernel, product:` names and held in `:persistent_term`
  (`platform/FR-035/S4`). Platform services read it here, never by naming
  the product.
  """
  @moduledoc tier: :public

  require Logger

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
          directions: [Lagrange.Product.Direction.t()],
          providers: [Lagrange.Product.Provider.t()],
          extensions: [Lagrange.Product.Extension.t()] | nil
        }

  @doc "Reads the configured product's declaration and caches it."
  @spec load!() :: t()
  def load! do
    product = Lagrange.Config.fetch_env!(:lagrange_kernel, :product)

    declaration = %{
      product: product,
      identity: Info.identity(product),
      subjects: Info.subjects(product),
      subject_names: Info.subject_names(product),
      channels: Lagrange.Product.channels(product),
      kinds: Enum.map(Info.kinds(product), & &1.name),
      meters: Info.meters(product),
      sources: Info.sources(product),
      capabilities: Info.capabilities(product),
      directions: Lagrange.Integrations.kernel_directions() ++ Info.directions(product),
      providers: Info.providers(product),
      extensions: Info.extensions(product)
    }

    cache(declaration)
  end

  @doc "The cached declaration, loading it on first use."
  @spec get() :: t()
  def get do
    case cached() do
      declaration when is_map(declaration) -> declaration
      _none -> load!()
    end
  end

  # Compiled for `:test`, a product a test scoped with the test kit's
  # `with_config/2` is that test's alone (`testing/FR-025`): its declaration
  # is built on each read and never cached, so the node's cache stays the
  # release's and tests with their own products run side by side.
  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    defp cache(declaration) do
      unless scoped?(), do: :persistent_term.put(@key, declaration)
      declaration
    end

    defp cached, do: if(scoped?(), do: nil, else: :persistent_term.get(@key, nil))

    defp scoped?,
      do: match?({:ok, _product}, LagrangeTestKit.Config.override(:lagrange_kernel, :product))
  else
    defp cache(declaration) do
      :persistent_term.put(@key, declaration)
      declaration
    end

    defp cached, do: :persistent_term.get(@key, nil)
  end

  @spec identity() :: map()
  def identity, do: get().identity

  @doc "Every subject a person can be notified of: the product's, then the platform's."
  @spec subject_names() :: [atom()]
  def subject_names, do: get().subject_names

  @spec subjects() :: [Lagrange.Product.Subject.t()]
  def subjects, do: get().subjects

  @doc """
  The module that sends `subject`: the product's declared sender, else the
  platform's own for a platform subject that has one, else `nil`.
  """
  @spec sender(atom()) :: module() | nil
  def sender(subject),
    do:
      Enum.find_value(subjects(), &(&1.name == subject && &1.sender)) ||
        Lagrange.Product.platform_sender(subject)

  @doc false
  @spec default?(atom()) :: boolean()
  def default?(subject), do: default_channels(subject) != []

  @doc """
  The channels `subject` goes on for a person who has not answered on them
  (`accounts/FR-092`): the product's declared default, `[:email]` for the
  platform's `:payment_due`, else none.
  """
  @spec default_channels(atom()) :: [atom()]
  def default_channels(:payment_due), do: [:email]

  def default_channels(subject),
    do: Enum.find_value(subjects(), [], &(&1.name == subject && &1.default_channels))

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

  @doc """
  Whether `channel` can deliver for organization `tenant_id`
  (`accounts/FR-093`): its adapter's `available_for?/1` when it has one,
  else `true`. An answer that raises counts as `false` and logs the channel.
  """
  @spec available_for?(atom(), Ash.UUID.t()) :: boolean()
  def available_for?(channel, tenant_id) do
    adapter = adapter(channel)

    if adapter && Code.ensure_loaded?(adapter) && function_exported?(adapter, :available_for?, 1) do
      try do
        adapter.available_for?(tenant_id) == true
      rescue
        exception ->
          Logger.warning(
            "channel #{inspect(channel)} could not say whether it delivers for #{tenant_id}, " <>
              "email instead: #{Exception.message(exception)}"
          )

          false
      end
    else
      true
    end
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

  @doc false
  @spec extensions() :: [Lagrange.Product.Extension.t()] | nil
  def extensions, do: get().extensions

  @doc """
  The providers offered for `direction` (`platform/FR-289`): every declared
  one, less the stubs when the release runs in production.
  """
  @spec providers(atom()) :: [Lagrange.Product.Provider.t()]
  def providers(direction),
    do: Enum.filter(get().providers, &(&1.direction == direction and offered?(&1)))

  @doc "The declared provider `name`, stub or not, or `nil`."
  @spec provider(atom()) :: Lagrange.Product.Provider.t() | nil
  def provider(name), do: Enum.find(get().providers, &(&1.name == name))

  @doc "Whether `provider` may be offered and used in this release: a stub only outside production."
  @spec offered?(Lagrange.Product.Provider.t()) :: boolean()
  def offered?(%{stub?: stub?}), do: not stub? or Lagrange.Integrations.release_env() != :prod

  @doc "The adapter of direction `name`, the platform's or the product's, or `nil`."
  @spec direction(atom()) :: module() | nil
  def direction(name), do: Enum.find_value(get().directions, &(&1.name == name && &1.adapter))

  @doc "Whether direction `name` is used by call (`platform/FR-362`), not delivered to."
  @spec call?(atom()) :: boolean()
  def call?(name), do: Enum.any?(get().directions, &(&1.name == name and &1.use == :call))
end
