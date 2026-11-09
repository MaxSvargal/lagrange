defmodule LagrangeGen.PlanTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan

  @operations [
    %{"slug" => "create_deal", "entity" => "Deal", "kind" => "create"},
    %{"slug" => "move_deal", "entity" => "Deal", "kind" => "update"},
    %{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}
  ]

  test "an entity without a scope is the visitor's, as plans before scopes were" do
    plan = Plan.decode!(~s({"entities": [{"name": "Deal"}]}))

    assert Plan.scope(hd(plan.entities)) == "visitor"
    assert plan.roles == %{}
    refute Plan.accounts?(plan)
    assert Plan.with_items(plan).items == []
  end

  test "scopes and roles survive encoding" do
    plan =
      Plan.new(%{
        "entities" => [%{"name" => "Deal", "scope" => "organization"}],
        "roles" => %{"recruiter" => ["create_deal"]}
      })

    decoded = plan |> Plan.encode() |> Plan.decode!()

    assert Plan.scope(hd(decoded.entities)) == "organization"
    assert decoded.roles == %{"recruiter" => ["create_deal"]}
  end

  test "an organization scope needs accounts and organizations" do
    plan = Plan.new(%{"entities" => [%{"name" => "Deal", "scope" => "organization"}]})

    assert Plan.with_items(plan).items == ["accounts", "organizations"]

    following = Plan.new(%{"entities" => [%{"name" => "Line", "follows" => "account"}]})
    assert Plan.with_items(following).items == ["accounts"]
  end

  test "with sign-in, a visitor's rows follow the account; other scopes stay" do
    plan =
      Plan.new(%{
        "items" => ["accounts"],
        "entities" => [
          %{"name" => "Task"},
          %{"name" => "Note", "scope" => "visitor"},
          %{"name" => "Post", "scope" => "public"},
          %{"name" => "Invoice", "scope" => "account"}
        ]
      })

    assert [
             %{"name" => "Task", "scope" => "visitor", "follows" => "account"},
             %{"name" => "Note", "scope" => "visitor", "follows" => "account"},
             %{"name" => "Post", "scope" => "public"} = post,
             %{"name" => "Invoice", "scope" => "account"} = invoice
           ] = Plan.with_owners(plan).entities

    refute Map.has_key?(post, "follows")
    refute Map.has_key?(invoice, "follows")
  end

  test "without sign-in, a visitor's rows stay the visitor's" do
    plan = Plan.new(%{"entities" => [%{"name" => "Task"}]})
    assert Plan.with_owners(plan) == plan
  end

  test "owner and admin run everything and member all but deletes, unless the plan says" do
    plan =
      Plan.new(%{
        "operations" => @operations,
        "roles" => %{"member" => ["create_deal"], "viewer" => []}
      })

    assert Plan.roles(%{plan | roles: %{}}) == %{
             "owner" => ["create_deal", "move_deal", "delete_deal"],
             "admin" => ["create_deal", "move_deal", "delete_deal"],
             "member" => ["create_deal", "move_deal"]
           }

    assert %{"member" => ["create_deal"], "viewer" => []} = Plan.roles(plan)
  end

  test "a recorded design entity keeps its scope when the design is derived again" do
    recorded =
      Plan.new(%{
        "entities" => [
          %{"name" => "Deal", "source" => "design", "scope" => "account", "follows" => "account"}
        ],
        "roles" => %{"recruiter" => ["create_deal"]}
      })

    derived = Plan.new(%{"entities" => [%{"name" => "Deal", "source" => "design"}]})
    merged = Plan.merge(recorded, derived)

    assert [%{"scope" => "account", "follows" => "account"}] = merged.entities
    assert merged.roles == %{"recruiter" => ["create_deal"]}
  end

  test "a patch adds roles" do
    plan = Plan.patch(Plan.new(%{"roles" => %{"a" => "*"}}), %{"roles" => %{"b" => ["x"]}})
    assert plan.roles == %{"a" => "*", "b" => ["x"]}
  end

  @plans [
    %{"name" => "free", "grants" => ["create_deal"], "limits" => %{"members" => 3, "Deal" => 10}},
    %{
      "name" => "pro",
      "price" => 2900,
      "currency" => "USD",
      "interval" => "month",
      "per" => "member",
      "trial_days" => 14,
      "grants" => "*",
      "limits" => %{"members" => 50}
    }
  ]

  test "plans survive encoding and bring in subscriptions and accounts" do
    plan = Plan.new(%{"plans" => @plans})
    decoded = plan |> Plan.encode() |> Plan.decode!()

    assert decoded.plans == @plans
    assert Plan.subscriptions?(decoded)
    assert Plan.accounts?(decoded)
    assert Plan.with_items(decoded).items == ["accounts", "subscriptions"]

    teams = %{decoded | entities: [%{"name" => "Deal", "scope" => "organization"}]}
    assert Plan.with_items(teams).items == ["accounts", "organizations", "subscriptions"]
  end

  test "recorded plans outlive a design that names none, and a patch replaces one by name" do
    recorded = Plan.new(%{"plans" => @plans})
    merged = Plan.merge(recorded, Plan.new(%{}))
    assert merged.plans == @plans

    patched = Plan.patch(merged, %{"plans" => [%{"name" => "pro", "price" => 3900}]})

    assert [%{"name" => "free"}, %{"name" => "pro", "price" => 3900, "source" => "agent"}] =
             patched.plans

    refute Plan.subscriptions?(Plan.new(%{}))
  end

  @tag scenario: "platform/FR-240/S4"
  test "platform/FR-240/S4 a page marked for members brings accounts" do
    plan =
      Plan.new(%{
        "entities" => [%{"name" => "Note"}],
        "pages" => [
          %{"path" => "/", "access" => "members"},
          %{"path" => "/about", "access" => "public"},
          %{"path" => "/help"}
        ]
      })

    assert Plan.members_pages(plan) == ["/"]
    assert Plan.accounts?(plan)
    assert Plan.with_items(plan).items == ["accounts"]

    open = %{plan | pages: Enum.map(plan.pages, &Map.delete(&1, "access"))}
    assert Plan.members_pages(open) == []
    refute Plan.accounts?(open)

    decoded = plan |> Plan.encode() |> Plan.decode!()
    assert Plan.members_pages(decoded) == ["/"]
  end
end
