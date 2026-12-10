defmodule Lagrange.Hosting.Product do
  @moduledoc """
  The port hosting reaches the product that generates applications through
  (`platform/FR-034`). The product names its implementation as
  `{Lagrange.Hosting.Extension, product: MyProduct.HostingPort}`.
  """
  @moduledoc tier: :extension

  @doc "The repository root holding the environment's source."
  @callback workspace(tenant_id :: String.t(), environment_id :: String.t()) ::
              {:ok, Path.t()} | {:error, term()}
  @doc "The preview state the product shows for a project."
  @callback preview(project :: struct(), keyword()) :: term()
  @doc "Releases what the product owns for a soft-deleted project."
  @callback delete_project(project :: struct(), keyword()) :: :ok | {:error, term()}
  @doc "The extra environment the generated application is built with."
  @callback build_env(environment :: struct()) :: [{String.t(), String.t()}]
  @doc "Whether generation of the application in `sandbox` is finished."
  @callback completion(sandbox :: struct(), keyword()) :: :ok | {:error, term()}

  @doc """
  The sender of a project's mail: `%{name:, address:, reply_to:}`, or `nil` for the
  platform's default (`sandbox/FR-1567`).
  """
  @callback mail_sender(project :: struct()) ::
              %{name: String.t(), address: String.t(), reply_to: String.t() | nil} | nil

  @doc """
  Counts, and with `yes: true` removes, the product's tenant work on this host, such
  as its projects and sites, through its own delete paths: one report per kind,
  built with `Lagrange.Hosting.Wipe.sweep/5` (`hosting/FR-1961`). Accounts,
  organizations and billing stay.
  """
  @callback wipe_tenant_work(keyword()) :: [Lagrange.Hosting.Wipe.report()]

  @optional_callbacks mail_sender: 1, wipe_tenant_work: 1

  @doc "The module the product registered under the extension's `:product` option, or `nil`."
  @spec impl() :: module() | nil
  def impl do
    Enum.find_value(Lagrange.Platform.Application.extensions(), fn
      {Lagrange.Hosting.Extension, options} -> options[:product]
      _other -> nil
    end)
  end

  @doc "Whether `module` implements this port."
  @spec port?(term()) :: boolean()
  def port?(module) do
    is_atom(module) and module != nil and match?({:module, _}, Code.ensure_compiled(module)) and
      __MODULE__ in List.flatten(Keyword.get_values(module.module_info(:attributes), :behaviour))
  end
end
