defmodule KitTest.LawExtension do
  @moduledoc false
  use Spark.Dsl.Extension, sections: []
end

defmodule KitTest.BareExtension do
  @moduledoc false
  use Spark.Dsl.Extension, sections: []
end

defmodule KitTest.MutantlessExtension do
  @moduledoc false
  use Spark.Dsl.Extension, sections: []
end

defmodule KitTest.LawKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.LawExtension]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []

  @impl true
  def laws(KitTest.LawExtension) do
    [
      %{
        key: :titled,
        requirement: "testing/FR-1267",
        mutant: {:remove_attribute, :title},
        run: fn resource ->
          if Ash.Resource.Info.attribute(resource, :title), do: :ok, else: {:error, "no title"}
        end
      }
    ]
  end

  @impl true
  def facts(_module), do: []
  @impl true
  def custom(_extension), do: []
  @impl true
  def ceiling, do: "test/law_kit.ceiling"
end

defmodule KitTest.SecondLawKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.LawExtension]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []

  @impl true
  def laws(KitTest.LawExtension) do
    [
      %{
        key: :keyed,
        requirement: "testing/FR-1267",
        mutant: {:remove_primary_key, :id},
        run: fn resource ->
          if Ash.Resource.Info.primary_key(resource) == [:id],
            do: :ok,
            else: {:error, "no id key"}
        end
      }
    ]
  end

  @impl true
  def facts(_module), do: []
  @impl true
  def custom(_extension), do: []
  @impl true
  def ceiling, do: "test/second_law_kit.ceiling"
end

defmodule KitTest.MutantlessKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.MutantlessExtension]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []

  @impl true
  def laws(KitTest.MutantlessExtension) do
    [%{key: :unproven, requirement: "testing/FR-1267", mutant: nil, run: fn _resource -> :ok end}]
  end

  @impl true
  def facts(_module), do: []
  @impl true
  def custom(_extension), do: []
  @impl true
  def ceiling, do: "test/mutantless_kit.ceiling"
end

defmodule KitTest.Lawful do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Lawful.Entry)
  end
end

defmodule KitTest.Lawful.Entry do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.Lawful,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.LawExtension]

  ets do
    private?(true)
  end

  actions do
    defaults([:read])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
  end
end

defmodule KitTest.InventoryExtension do
  @moduledoc false
  use Spark.Dsl.Extension, sections: []
end

defmodule KitTest.CustomExtension do
  @moduledoc false
  use Spark.Dsl.Extension, sections: []
end

defmodule KitTest.ActionsKit do
  @moduledoc false

  @doc false
  def facts(resource) do
    actions =
      for action <- Ash.Resource.Info.actions(resource),
          do: %{kind: :action, name: action.name, checker: :acts}

    identities =
      for identity <- Ash.Resource.Info.identities(resource),
          do: %{kind: :identity, name: identity.name, checker: nil}

    actions ++ identities
  end

  @doc false
  def laws do
    [
      %{
        key: :acts,
        requirement: "testing/FR-1268",
        mutant: {:remove_action, :read},
        run: fn resource ->
          if Ash.Resource.Info.actions(resource) == [], do: {:error, "no action"}, else: :ok
        end
      }
    ]
  end
end

defmodule KitTest.InventoryKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.InventoryExtension]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []
  @impl true
  def laws(_extension), do: KitTest.ActionsKit.laws()
  @impl true
  def facts(resource), do: KitTest.ActionsKit.facts(resource)
  @impl true
  def custom(_extension), do: []
  @impl true
  def ceiling, do: "test/inventory_kit.ceiling"
end

defmodule KitTest.CustomKit do
  @moduledoc false
  @behaviour LagrangeTestKit.Kit

  @impl true
  def extensions, do: [KitTest.CustomExtension]
  @impl true
  def verifiers(_extension), do: []
  @impl true
  def generators(_extension), do: []
  @impl true
  def laws(_extension), do: KitTest.ActionsKit.laws()
  @impl true
  def facts(resource), do: KitTest.ActionsKit.facts(resource)
  @impl true
  def custom(_extension), do: [{:identity, :by_code, "checked by the provider's import"}]
  @impl true
  def ceiling, do: "test/custom_kit.ceiling"
end

defmodule KitTest.Inventoried do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Inventoried.Code)
  end
end

defmodule KitTest.Inventoried.Code do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.Inventoried,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.InventoryExtension]

  ets do
    private?(true)
  end

  actions do
    defaults([:read])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:code, :string, allow_nil?: false, public?: true)
  end

  identities do
    identity(:by_code, [:code], pre_check_with: KitTest.Inventoried)
  end
end

defmodule KitTest.Customized do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Customized.Code)
  end
end

defmodule KitTest.Customized.Code do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.Customized,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.CustomExtension]

  ets do
    private?(true)
  end

  actions do
    defaults([:read])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:code, :string, allow_nil?: false, public?: true)
  end

  identities do
    identity(:by_code, [:code], pre_check_with: KitTest.Customized)
  end
end
