defmodule Lagrange.Hosting.ApplicationSetting.Changes.RecordChange do
  @moduledoc "Keeps the replaced value and the new one as a change row."
  use Ash.Resource.Change

  alias Lagrange.Hosting.ApplicationSetting
  alias Lagrange.Hosting.ApplicationSettingChange

  @impl true
  def change(changeset, _opts, _context) do
    from = ApplicationSetting.effective(changeset.data)

    Ash.Changeset.after_action(changeset, fn _changeset, setting ->
      Ash.create!(
        ApplicationSettingChange,
        %{
          setting_id: setting.id,
          owner_ref: setting.owner_ref,
          from: from,
          to: setting.value,
          changed_by: setting.changed_by
        },
        action: :record,
        authorize?: false
      )

      {:ok, setting}
    end)
  end
end
