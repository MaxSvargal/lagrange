defmodule LagrangeAdminWeb.ProductAdmin.Validate do
  @moduledoc """
  The faults of a product admin declaration, as values (`admin-console/FR-058`,
  `admin-console/FR-059`, `testing/FR-052`). The verifiers raise one
  `Spark.Error.DslError` per entry.
  """
  @moduledoc tier: :internal

  alias LagrangeAdminWeb.ProductAdmin.{Page, Preview, Section}

  @type kind ::
          :platform_path
          | :duplicate_page
          | :unknown_group
          | :missing_module
          | :outside_product
          | :platform_section
          | :duplicate_section

  @type declaration :: %{
          optional(:pages) => [Page.t()],
          optional(:run_sections) => [Section.t()],
          optional(:tenant_sections) => [Section.t()],
          optional(:prompt_previews) => [Preview.t()]
        }

  @type located :: {kind(), [atom() | String.t()], struct(), String.t()}

  @spec errors(declaration()) :: [{kind(), String.t()}]
  def errors(declaration) do
    for {kind, _path, _entity, message} <- located(declaration), do: {kind, message}
  end

  @doc "Each fault with the DSL path and entity it is declared at."
  @spec located(declaration()) :: [located()]
  def located(declaration), do: paths(declaration) ++ modules(declaration)

  @doc "The faults `Verifiers.Paths` raises: page paths and groups, tenant section names."
  @spec paths(declaration()) :: [located()]
  def paths(declaration) do
    pages = Map.get(declaration, :pages, [])
    platform = MapSet.new(LagrangeAdminWeb.Pages.platform(), & &1.path)
    groups = Keyword.keys(LagrangeAdminWeb.Pages.groups())

    page_errors =
      pages
      |> Enum.with_index()
      |> Enum.flat_map(fn {page, index} ->
        [
          page.path in platform &&
            {:platform_path, "page #{page.path} is a platform page's path"},
          Enum.any?(Enum.take(pages, index), &(&1.path == page.path)) &&
            {:duplicate_page, "page #{page.path} is declared twice"},
          page.group not in [nil | groups] &&
            {:unknown_group,
             "page #{page.path}'s group #{inspect(page.group)} is not one of #{inspect(groups)}"}
        ]
        |> Enum.filter(& &1)
        |> Enum.map(fn {kind, message} -> {kind, [:pages, page.path], page, message} end)
      end)

    sections = Map.get(declaration, :tenant_sections, [])

    section_errors =
      sections
      |> Enum.with_index()
      |> Enum.flat_map(fn {section, index} ->
        [
          section.name in LagrangeAdminWeb.TenantSection.platform() &&
            {:platform_section,
             "tenant section #{inspect(section.name)} is a platform section's name"},
          Enum.any?(Enum.take(sections, index), &(&1.name == section.name)) &&
            {:duplicate_section, "tenant section #{inspect(section.name)} is declared twice"}
        ]
        |> Enum.filter(& &1)
        |> Enum.map(fn {kind, message} ->
          {kind, [:tenant_sections, section.name], section, message}
        end)
      end)

    page_errors ++ section_errors
  end

  @doc "The faults `Verifiers.Modules` raises: named modules that do not exist or sit outside the product."
  @spec modules(declaration()) :: [located()]
  def modules(declaration) do
    pages = Map.get(declaration, :pages, [])

    named =
      for(
        page <- pages,
        page.live_resource,
        do: {[:pages, page.path], page, "page #{page.path}'s live_resource", page.live_resource}
      ) ++
        for(
          section <- Map.get(declaration, :run_sections, []),
          do:
            {[:run_sections, section.name], section, "run section #{inspect(section.name)}",
             section.module}
        ) ++
        for(
          section <- Map.get(declaration, :tenant_sections, []),
          do:
            {[:tenant_sections, section.name], section, "tenant section #{inspect(section.name)}",
             section.module}
        ) ++
        for(
          preview <- Map.get(declaration, :prompt_previews, []),
          do:
            {[:prompt_previews, preview.prefix], preview,
             "prompt preview #{inspect(preview.prefix)}", preview.module}
        )

    missing =
      for {path, entity, what, module} <- named,
          not match?({:module, _}, Code.ensure_compiled(module)) do
        {:missing_module, path, entity, "#{what} #{inspect(module)} is no module"}
      end

    outside =
      for page <- pages,
          page.live_resource,
          not match?([_root, "Product" | _], Module.split(page.live_resource)) do
        {:outside_product, [:pages, page.path], page,
         "page #{page.path}'s live_resource #{inspect(page.live_resource)} is not named under a root's Product namespace"}
      end

    missing ++ outside
  end
end
