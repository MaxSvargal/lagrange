defmodule Lagrange.Hosting.Publish.Prover do
  @moduledoc """
  The port a publish proves an environment's workspace through
  (`sandbox/FR-248`): the platform decides that an unproven tree is not
  published; what proving means belongs to the product.

  The implementation is named at `config :lagrange_hosting, Lagrange.Hosting.Publish,
  prover: Module`. A node with none refuses to boot (`verify_configured!/0`),
  because a publish that could not prove would publish an unproven version.
  """
  @moduledoc tier: :extension

  @type outcome :: {:passed, map()} | {:failed, map()} | {:not_run, term()}

  @doc "The proof of `environment`'s workspace at `workspace`."
  @callback environment(environment :: struct(), workspace :: String.t()) :: outcome()

  @doc "The configured prover module, or raises naming the missing key."
  @spec module!() :: module()
  def module! do
    case :lagrange_hosting
         |> Lagrange.Config.get_env(Lagrange.Hosting.Publish, [])
         |> Keyword.get(:prover) do
      module when is_atom(module) and not is_nil(module) ->
        module

      _unset ->
        raise ArgumentError,
              "config :lagrange_hosting, Lagrange.Hosting.Publish, prover: is not set; a publish " <>
                "cannot prove a version without one, so the node refuses to boot"
    end
  end

  @doc "Raises at boot when no prover is configured; `:ok` otherwise."
  @spec verify_configured!() :: :ok
  def verify_configured! do
    _ = module!()
    :ok
  end
end
