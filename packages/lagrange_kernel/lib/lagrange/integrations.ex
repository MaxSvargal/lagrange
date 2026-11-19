defmodule Lagrange.Integrations do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  An organization's connections to outside providers (`platform/FR-289` to
  `platform/FR-295`). A product declares the providers it offers in its
  product declaration:

      integrations do
        provider :smsc, direction: :sms, adapter: MyApp.Smsc
        provider :fake_sms, direction: :sms, adapter: Lagrange.Integrations.Providers.Stub, stub?: true
      end

  and writes one `Lagrange.Integrations.Provider` adapter per provider. The
  platform's directions are `:sms` and `:mail`; a product adds its own with
  `direction :name, adapter: MyApp.Direction`.
  """
  @moduledoc tier: :public

  alias Lagrange.Integrations.{Directions, Failure}
  alias Lagrange.Product.{Declaration, Direction}

  @env Mix.env()
  @kernel_directions [
    %Direction{name: :sms, adapter: Directions.Sms},
    %Direction{name: :mail, adapter: Directions.Mail}
  ]

  @doc "The directions the platform declares itself."
  @spec kernel_directions() :: [Direction.t()]
  def kernel_directions, do: @kernel_directions

  @doc false
  @spec kernel_direction_names() :: [atom()]
  def kernel_direction_names, do: Enum.map(@kernel_directions, & &1.name)

  @doc """
  The environment the release runs in: the one the platform was compiled
  for, unless `config :lagrange_kernel, :release_env` says otherwise.
  """
  @spec release_env() :: atom()
  def release_env, do: Lagrange.Config.get_env(:lagrange_kernel, :release_env, @env)

  @doc "The providers offered for `direction`; stubs are left out in production (`platform/FR-289`)."
  @spec providers(atom()) :: [Lagrange.Product.Provider.t()]
  def providers(direction), do: Declaration.providers(direction)

  @doc """
  The adapter that serves provider `name`. A provider the product does not
  declare, or a stub in production, is a permanent failure (`platform/FR-289`):
  every delivery and check resolves its adapter here.
  """
  @spec adapter(atom()) :: {:ok, module()} | {:error, Failure.t()}
  def adapter(name) do
    case Declaration.provider(name) do
      nil ->
        {:error, %Failure{reason: "provider #{inspect(name)} is not declared", permanent?: true}}

      provider ->
        if Declaration.offered?(provider),
          do: {:ok, provider.adapter},
          else:
            {:error,
             %Failure{
               reason: "provider #{inspect(name)} is a stub, not used in production",
               permanent?: true
             }}
    end
  end
end
