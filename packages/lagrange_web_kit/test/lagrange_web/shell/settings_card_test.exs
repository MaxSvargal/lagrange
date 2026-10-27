defmodule LagrangeWeb.Shell.SettingsCardTest do
  use ExUnit.Case, async: true

  alias LagrangeWeb.Shell.SettingsCard

  @tag subject: "LagrangeWeb.Shell.SettingsCard/notification-row-naming-subject-reads"
  test "a notification row naming a subject reads the stored preference, absent is off (studio/FR-200)" do
    row = %{subject: :member_joined}

    assert {:live_switch, true,
            %{event: "toggle_notification", values: %{subject: :member_joined}}} =
             SettingsCard.notification_control(row, %{member_joined: true})

    assert {:live_switch, false, _} = SettingsCard.notification_control(row, %{})

    assert SettingsCard.notification_control(%{control: {:button, "Add"}}, %{}) ==
             {:button, "Add"}
  end

  @tag subject: "LagrangeWeb.Shell.SettingsCard/resolved-rows-decide-statement-live"
  test "resolved rows decide the statement: one live, one marked (studio/FR-200)" do
    cards =
      SettingsCard.resolve_controls(
        [
          %{
            title: "Mail",
            rows: [
              %{label: "Joins", subject: :member_joined},
              %{label: "Digest", control: {:switch, false}}
            ]
          }
        ],
        &SettingsCard.notification_control(&1, %{})
      )

    assert [%{rows: [%{control: {:live_switch, false, _}}, %{control: {:switch, false}}]}] = cards
    refute SettingsCard.unbuilt_control?(hd(hd(cards).rows).control)
  end
end
