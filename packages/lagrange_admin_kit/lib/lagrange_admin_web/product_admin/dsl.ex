defmodule LagrangeAdminWeb.ProductAdmin.Dsl do
  @moduledoc "The sections of a product's admin declaration: `pages`, `run_sections`, `tenant_sections` and `prompt_previews`."
  @moduledoc tier: :internal

  alias LagrangeAdminWeb.ProductAdmin.{Page, Preview, Section, Verifiers}

  @page %Spark.Dsl.Entity{
    name: :page,
    describe: "A sidebar entry, and the LiveResource mounted at its path when it names one.",
    examples: [
      "page \"/promos\", label: \"Promos\", icon: \"hero-gift\", live_resource: MyAppAdminWeb.Promos"
    ],
    target: Page,
    args: [:path],
    schema: [
      path: [type: :string, required: true],
      label: [type: :string, required: true],
      icon: [type: :string, required: true, doc: "A heroicon name, as `hero-camera`."],
      group: [type: :atom, doc: "The sidebar group, one of `LagrangeAdminWeb.Pages.groups/0`."],
      live_resource: [
        type: :module,
        doc: "An `LagrangeAdminWeb.LiveResource` mounted at the path."
      ],
      only: [type: {:list, :atom}, default: [:index], doc: "The LiveResource's actions."],
      nav?: [type: :boolean, default: true, doc: "Whether the sidebar lists it."]
    ]
  }

  @pages %Spark.Dsl.Section{
    name: :pages,
    describe: "The product's pages, in sidebar order.",
    examples: [
      """
      pages do
        page "/promos", label: "Promos", icon: "hero-gift"
      end
      """
    ],
    entities: [@page]
  }

  @section %Spark.Dsl.Entity{
    name: :section,
    describe: "A section of the run page, an `LagrangeAdminWeb.RunSection`.",
    examples: ["section :build, MyAppAdminWeb.BuildSection"],
    target: Section,
    args: [:name, :module],
    schema: [name: [type: :atom, required: true], module: [type: :module, required: true]]
  }

  @run_sections %Spark.Dsl.Section{
    name: :run_sections,
    describe: "The sections the run page shows after the engine's run, in order.",
    examples: [
      """
      run_sections do
        section :build, MyAppAdminWeb.BuildSection
      end
      """
    ],
    entities: [@section]
  }

  @tenant_section %Spark.Dsl.Entity{
    name: :section,
    describe: "A paged section of the tenant page, an `LagrangeAdminWeb.TenantSection`.",
    examples: ["section :projects, MyAppAdminWeb.ProjectsSection"],
    target: Section,
    args: [:name, :module],
    schema: [name: [type: :atom, required: true], module: [type: :module, required: true]]
  }

  @tenant_sections %Spark.Dsl.Section{
    name: :tenant_sections,
    describe: "The sections the tenant page shows before its audit events, in order.",
    examples: [
      """
      tenant_sections do
        section :projects, MyAppAdminWeb.ProjectsSection
      end
      """
    ],
    entities: [@tenant_section]
  }

  @preview %Spark.Dsl.Entity{
    name: :preview,
    describe: "The preview of every prompt whose subject starts with the prefix.",
    examples: ["preview \"brand.\", MyAppAdminWeb.BrandPreview"],
    target: Preview,
    args: [:prefix, :module],
    schema: [prefix: [type: :string, required: true], module: [type: :module, required: true]]
  }

  @prompt_previews %Spark.Dsl.Section{
    name: :prompt_previews,
    describe: "The prompt page's previews, an `LagrangeAdminWeb.PromptPreview` each.",
    examples: [
      """
      prompt_previews do
        preview "brand.", MyAppAdminWeb.BrandPreview
      end
      """
    ],
    entities: [@preview]
  }

  use Spark.Dsl.Extension,
    sections: [@pages, @run_sections, @tenant_sections, @prompt_previews],
    verifiers: [Verifiers.Modules, Verifiers.Paths]
end
