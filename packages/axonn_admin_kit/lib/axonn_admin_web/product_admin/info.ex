defmodule AxonnAdminWeb.ProductAdmin.Info do
  @moduledoc "Reads a product's admin declaration (`admin-console/FR-059`)."

  alias AxonnAdminWeb.ProductAdmin.{Page, Preview, Section}
  alias Spark.Dsl.Extension

  @doc """
  The declaration the mounting endpoint names (`AxonnAdminKit.Endpoint`);
  `nil` while the kit compiles ahead of the product.
  """
  @spec configured() :: module() | nil
  def configured do
    endpoint = AxonnAdminWeb.endpoint()
    if Code.ensure_loaded?(endpoint), do: endpoint.product_admin()
  end

  @spec pages(module() | nil) :: [Page.t()]
  def pages(nil), do: []
  def pages(product), do: Extension.get_entities(product, [:pages])

  @doc "A declared page as an `AxonnAdminWeb.Pages` page, its LiveResource named under `AxonnAdminWeb`."
  @spec page(Page.t()) :: map()
  def page(%Page{} = declared) do
    page = Map.take(declared, [:path, :label, :icon, :group, :nav?])

    case declared.live_resource do
      nil -> page
      module -> Map.merge(page, %{live_resource: relative(module), only: declared.only})
    end
  end

  @doc "The declared pages the router mounts as LiveResources, as `page/1` gives them."
  @spec live_resources(module() | nil) :: [map()]
  def live_resources(product),
    do: for(%Page{live_resource: module} = page <- pages(product), module, do: page(page))

  defp relative(module) do
    case Module.split(module) do
      ["AxonnAdminWeb" | rest] -> Module.concat(rest)
      _ -> module
    end
  end

  @spec run_sections(module() | nil) :: [Section.t()]
  def run_sections(nil), do: []
  def run_sections(product), do: Extension.get_entities(product, [:run_sections])

  @spec tenant_sections(module() | nil) :: [Section.t()]
  def tenant_sections(nil), do: []
  def tenant_sections(product), do: Extension.get_entities(product, [:tenant_sections])

  @spec prompt_previews(module() | nil) :: [Preview.t()]
  def prompt_previews(nil), do: []
  def prompt_previews(product), do: Extension.get_entities(product, [:prompt_previews])

  @doc "The preview whose prefix starts `subject`, or `nil`."
  @spec prompt_preview(module() | nil, String.t()) :: Preview.t() | nil
  def prompt_preview(product, subject),
    do: Enum.find(prompt_previews(product), &String.starts_with?(subject, &1.prefix))
end
