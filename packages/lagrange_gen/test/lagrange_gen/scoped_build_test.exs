defmodule LagrangeGen.ScopedBuildTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan

  @fields [%{"name" => "title", "type" => "string", "required" => true}]

  defp plan(scope, extra \\ %{}) do
    Plan.new(%{
      "render" => "live",
      "entities" => [Map.merge(%{"name" => "Deal", "scope" => scope, "fields" => @fields}, extra)],
      "operations" => [
        %{"slug" => "create_deal", "entity" => "Deal", "kind" => "create", "inputs" => ["title"]},
        %{"slug" => "update_deal", "entity" => "Deal", "kind" => "update", "inputs" => ["title"]},
        %{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}
      ]
    })
  end

  defp render(plan), do: Plan.render(plan, app: "tasks")

  test "a visitor entity builds the same bytes whether its scope is named or not" do
    named = render(plan("visitor"))
    unnamed = render(%{plan("visitor") | entities: [%{"name" => "Deal", "fields" => @fields}]})

    assert named == unnamed
    assert named["lib/tasks_web/operations.ex"] =~ "def run(:create_deal, params, visitor) do"
    refute Enum.any?(named, fn {_path, source} -> source =~ ~r/Accounts|tenant:|actor:/ end)
  end

  test "an organization entity is read and written as the who's organization, as its role allows" do
    files = render(plan("organization"))
    resource = files["lib/tasks/content/deal.ex"]

    assert resource =~ "strategy :attribute"
    assert resource =~ "attribute :organization_id"
    assert resource =~ "authorize_if Tasks.Accounts.Checks.Member"

    for slug <- ~w(create_deal update_deal delete_deal) do
      assert resource =~ "authorize_if {Tasks.Accounts.Checks.Role, operation: :#{slug}}"
    end

    refute resource =~ "visitor_id"

    assert files["lib/tasks_web/page_data.ex"] =~
             "import LagrangeApp.Who, only: [as: 2, member: 1]"

    assert files["lib/tasks_web/page_data.ex"] =~ "deals: records(as(member(who),"
    assert files["lib/tasks_web/operations.ex"] =~ "do: act.(actor: user, tenant: organization)"
    assert files["lib/tasks_web/operations.ex"] =~ "Ash.destroy([action: :delete_deal] ++ scope)"

    assert files["test/tasks_web/operations/delete_deal_test.exs"] =~
             "aimed at another organization's row, it changes nothing"
  end

  test "an account entity is related to its actor and read only through it" do
    files = render(plan("account"))
    resource = files["lib/tasks/content/deal.ex"]

    assert resource =~ "change relate_actor(:user)"
    assert resource =~ "authorize_if relates_to_actor_via(:user)"
    assert resource =~ "belongs_to :user, Tasks.Accounts.User"
    assert files["lib/tasks_web/page_data.ex"] =~ "deals: records(as(person(who),"

    assert files["test/tasks_web/operations/update_deal_test.exs"] =~
             "aimed at another account's row, it changes nothing"
  end

  @tag scenario: "platform/FR-250/S4"
  test "an account-scoped resource carries no tenant isolation extension or policy" do
    resource = render(plan("account"))["lib/tasks/content/deal.ex"]

    refute resource =~ "Lagrange.Resource"
    refute resource =~ "tenant_isolation"
    refute resource =~ "isolated?"
    refute resource =~ "multitenancy"
    refute resource =~ "lagrange_tenant"
    assert resource =~ "uuid_primary_key :id"
  end

  test "a visitor entity that follows the account is read for the person once signed in" do
    files = render(plan("visitor", %{"follows" => "account"}))

    assert files["lib/tasks/content/deal.ex"] =~ "read :for_person do"
    assert files["lib/tasks/content/deal.ex"] =~ "attribute :user_id, :uuid"

    assert files["lib/tasks_web/page_data.ex"] =~
             "list_deals_for_person(who.visitor_id, user_id(who), query)"

    assert files["lib/tasks_web/operations.ex"] =~
             "force_change_attribute(:user_id, user_id(who))"
  end

  test "every file a scoped plan builds is Elixir that parses" do
    for scope <- ~w(organization account visitor),
        {path, source} <- render(plan(scope, %{"follows" => "account"})),
        Path.extname(path) in [".ex", ".exs"] do
      assert {:ok, _quoted} = Code.string_to_quoted(source), path
    end
  end
end
