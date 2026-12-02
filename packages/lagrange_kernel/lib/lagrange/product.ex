defmodule Lagrange.Product do
  use Lagrange.Boundary,
    deps: [Lagrange.Platform.Config],
    dirty_xrefs: [Lagrange.Integrations, Lagrange.Platform.Application]

  @moduledoc """
  The declaration a product makes of the facts the platform serves it by
  (`platform/FR-035`). A release names one product in
  `config :lagrange_kernel, product:`; `Lagrange.Product.Info` reads it at run time.
  """
  @moduledoc tier: :extension
  use Spark.Dsl, default_extensions: [extensions: [Lagrange.Product.Dsl]]

  @platform_subjects [:member_joined, :payment_due, :integration_failing]
  @platform_senders %{integration_failing: Lagrange.Integrations.Senders.IntegrationFailing}
  @platform_kinds []
  @units [:token, :request, :megabyte]
  @checkout Path.expand("../../../..", __DIR__)

  @impl Spark.Dsl
  def handle_opts(opts) do
    app = opts[:otp_app] || Mix.Project.config()[:app]

    quote do
      @persist {:product_app, unquote(app)}
    end
  end

  @doc "The notification subjects the platform owns; a product may not declare them."
  @spec platform_subjects() :: [atom()]
  def platform_subjects, do: @platform_subjects

  @doc "The sender of a platform subject `Lagrange.Accounts.Notification.notify/5` tells, or `nil`."
  @spec platform_sender(atom()) :: module() | nil
  def platform_sender(subject), do: Map.get(@platform_senders, subject)

  @doc "The guidance kinds the platform owns; a product may not declare them."
  @spec platform_kinds() :: [atom()]
  def platform_kinds, do: @platform_kinds

  @doc "The units a meter may count in."
  @spec units() :: [atom()]
  def units, do: @units

  @doc """
  The notification channels `product` declares whose adapter is available in
  this release, in declaration order. `all: true` gives every declared
  channel, available or not.
  """
  @spec channels(module(), keyword()) :: [Lagrange.Product.Channel.t()]
  def channels(product, opts \\ []) do
    declared =
      for %Lagrange.Product.Channel{} = channel <-
            Spark.Dsl.Extension.get_entities(product, [:notifications]),
          do: channel

    if Keyword.get(opts, :all, false), do: declared, else: Enum.filter(declared, &available?/1)
  end

  defp available?(%{adapter: adapter}) do
    Code.ensure_loaded(adapter)
    not function_exported?(adapter, :available?, 0) or adapter.available?()
  end

  @doc """
  The framework checkout the product's Lagrange packages resolve from
  (`platform/FR-079`): the one holding `lagrange_kernel` among the current
  Mix project's dependencies, else the one this module was compiled from.
  """
  @spec framework_root() :: Path.t()
  def framework_root do
    with true <- Code.ensure_loaded?(Mix.Project),
         true <- Mix.Project.get() != nil,
         kernel when is_binary(kernel) <- Mix.Project.deps_paths()[:lagrange_kernel] do
      Path.expand("../..", kernel)
    else
      _outside_a_product -> @checkout
    end
  end
end
