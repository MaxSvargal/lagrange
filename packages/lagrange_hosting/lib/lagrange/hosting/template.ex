defmodule Lagrange.Hosting.Template do
  @moduledoc """
  the product's binding of `AshSandbox.TemplateTemplate`.

  Records which pre-built templates exist, so provisioning fails naming a
  missing one rather than starting an empty environment.
  """
  use AshSandbox.TemplateTemplate,
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_resource, :repo),
    table: "hosting_templates"
end
