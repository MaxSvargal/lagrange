defmodule LagrangeGen.EntitlementsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.{Accounts, Entitlements, Plan}

  test "a team's invitation, membership and page all carry the plan's member limit" do
    spell = &Accounts.spell(&1, "tasks")

    files = %{
      "lib/tasks/accounts/membership.ex" =>
        spell.(LagrangeGen.Template.read(:lagrange_gen, "accounts/organizations/membership.ex")),
      "lib/tasks_web/controllers/invitation_controller.ex" =>
        spell.(
          LagrangeGen.Template.read(
            :lagrange_gen,
            "accounts/organizations/invitation_controller.ex"
          )
        ),
      "lib/tasks_web/controllers/invitation_html.ex" =>
        spell.(
          LagrangeGen.Template.read(:lagrange_gen, "accounts/organizations/invitation_html.ex")
        )
    }

    wired = Entitlements.wire(files, "tasks", %Plan{items: ["organizations", "subscriptions"]})
    controller = wired["lib/tasks_web/controllers/invitation_controller.ex"]

    assert wired["lib/tasks/accounts/membership.ex"] =~ "Changes.Within, key: \"members\""
    assert controller =~ "Tasks.Billing.Entitlements.room"
    assert controller =~ "Tasks.Accounts.Refusal.find"
    assert wired["lib/tasks_web/controllers/invitation_html.ex"] =~ "<% :refused -> %>"
    assert {:ok, _quoted} = Code.string_to_quoted(controller)
  end
end
