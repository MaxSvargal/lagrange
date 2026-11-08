defmodule Lagrange.Engine.FlowSettingsIndexTest do
  @moduledoc "`engine/FR-604`: flow settings are indexed by tenant and id."
  use Lagrange.Engine.Test.DataCase, async: true

  @moduletag scenario: "engine/FR-604/S1"
  @moduletag subject: "engine/FR-604/S1"

  test "engine_flow_settings has an index keyed on (tenant_id, id)" do
    %{rows: rows} =
      Repo.query!("SELECT indexdef FROM pg_indexes WHERE tablename = 'engine_flow_settings'")

    assert Enum.any?(List.flatten(rows), &(&1 =~ "(tenant_id, id)"))
  end
end
