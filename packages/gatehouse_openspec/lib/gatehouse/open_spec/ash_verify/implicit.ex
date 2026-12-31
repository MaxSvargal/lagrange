defmodule Gatehouse.OpenSpec.AshVerify.Implicit do
  @moduledoc """
  The facts a product's Ash extensions add, which no contract names and creep
  leaves out (`verification/FR-1219`). A product lists its modules under
  `openspec: [ash_verify: [implicit: [...]]]`.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.AshVerify.Facts

  @doc """
  The criterion ids the extensions of `resource` add, given its own `facts`
  by full id. An id is full, or relative to the resource
  (`attribute:tenant_id`); `resource:<M>` alone covers every fact of `<M>`.
  """
  @callback implicit(resource :: module(), facts :: map()) :: [String.t()]

  @doc false
  @spec ids([module()], [{module(), module()}], map()) :: [String.t()]
  def ids(modules, resources, actual) do
    facts = Facts.by_resource(actual)

    for {_domain, resource} <- resources,
        r = "resource:" <> inspect(resource),
        own = Map.get(facts, r, %{}),
        module <- modules,
        id <- module.implicit(resource, own),
        uniq: true,
        do: if(String.starts_with?(id, "resource:"), do: id, else: "#{r}/#{id}")
  end
end
