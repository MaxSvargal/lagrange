defmodule KitTest.Lawful do
  @moduledoc false
  @section %Spark.Dsl.Section{name: :lawful, schema: [strict?: [type: :boolean, default: true]]}

  use Spark.Dsl.Extension, sections: [@section]
end

defmodule KitTest.Unkitted do
  @moduledoc false
  @section %Spark.Dsl.Section{name: :unkitted, schema: [on?: [type: :boolean]]}

  use Spark.Dsl.Extension, sections: [@section]
end

defmodule KitTest.Ledger do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Entry)
  end
end

defmodule KitTest.Entry do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.Ledger,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.Lawful]

  ets do
    private?(true)
  end

  actions do
    defaults([:read, create: [:code]])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:code, :string, allow_nil?: false, public?: true)
  end

  identities do
    identity(:by_code, [:code], pre_check_with: KitTest.Ledger)
  end
end

defmodule KitTest.ActionsKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.Lawful]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []

  @impl true
  def laws(KitTest.Lawful) do
    [
      %{
        key: :actions_read_back,
        requirement: "testing/FR-1267",
        mutant: "drop the create action's accept list",
        covers: [:action],
        run: &ran(__MODULE__, :actions_read_back, &1)
      }
    ]
  end

  @impl true
  def facts(resource) do
    for(a <- Ash.Resource.Info.actions(resource), do: {:action, a.name}) ++
      for i <- Ash.Resource.Info.identities(resource), do: {:identity, i.name}
  end

  @impl true
  def custom(_resource), do: Process.get({__MODULE__, :custom}, [])

  @impl true
  def ceiling, do: "hand_lines.ceiling"

  @doc false
  def ran(kit, key, declaration) do
    send(self(), {:law_ran, kit, key, declaration})
    :ok
  end
end

defmodule KitTest.SecondKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.Lawful]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []

  @impl true
  def laws(KitTest.Lawful) do
    [
      %{
        key: :strict_holds,
        requirement: "testing/FR-1267",
        mutant: Process.get({__MODULE__, :mutant}, "turn strict? off"),
        covers: [:section],
        run: &KitTest.ActionsKit.ran(__MODULE__, :strict_holds, &1)
      }
    ]
  end

  @impl true
  def facts(_resource), do: []
  @impl true
  def custom(_resource), do: []
  @impl true
  def ceiling, do: "hand_lines.ceiling"

  @impl true
  def assert_laws(domains, opts) do
    send(self(), {:asserted, __MODULE__, domains, opts})
    if why = Process.get({__MODULE__, :fails}), do: raise(ExUnit.AssertionError, message: why)
    :ok
  end
end
