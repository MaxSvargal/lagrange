defmodule Axonn.Platform.Isolation.CompletenessTest do
  @moduledoc "`platform/FR-007`: no tenant-scoped resource is left without a case or a reason."
  use ExUnit.Case, async: true

  alias Axonn.Resource.Test.Isolation

  test "platform/FR-007: every tenant-scoped resource of the configured domains is covered" do
    domains = Application.fetch_env!(:axonn, :ash_domains)
    assert Isolation.uncovered(domains, Isolation.platform_exceptions()) == []
  end
end
