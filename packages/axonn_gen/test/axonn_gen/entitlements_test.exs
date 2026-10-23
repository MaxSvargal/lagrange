defmodule AxonnGen.EntitlementsTest do
  use ExUnit.Case, async: true

  alias AxonnGen.{Accounts, Entitlements, Plan}
  alias AxonnGen.Accounts.TeamSources

  test "a team's invitation, membership and page all carry the plan's member limit" do
    spell = &Accounts.spell(&1, "tasks")

    files = %{
      "lib/tasks/accounts/membership.ex" => spell.(TeamSources.membership()),
      "lib/tasks_web/controllers/invitation_controller.ex" =>
        spell.(TeamSources.invitation_controller()),
      "lib/tasks_web/controllers/invitation_html.ex" => spell.(TeamSources.invitation_html())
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
