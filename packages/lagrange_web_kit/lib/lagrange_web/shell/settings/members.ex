defmodule LagrangeWeb.Shell.Settings.Members do
  @moduledoc """
  An organization's members region: the roster, outstanding invitations, the
  invite form and member removal (`accounts/FR-047`).

  - Nothing implies a role; the roster is oldest grant first.
  - Copy states what happened: an invitation was sent, removal ends access.
  - A grant whose account is `nil` still renders, unnamed, so it can be
    removed.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.SettingsCard
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Input
  alias LagrangeWeb.Shell.UI.Separator

  attr :members, :any, required: true
  attr :invitations, :any, required: true
  attr :invite_form, :any, required: true
  attr :invite_notice, :any, required: true
  attr :current_user_id, :string, required: true
  attr :founder_id, :string, default: nil, doc: "`Tenant.created_by_id`; `nil` when unknown."
  attr :confirming_removal_of, :string, required: true

  @doc "The members region."
  def members(assigns) do
    ~H"""
    <SettingsCard.settings_section
      slug="members"
      title={gettext("Members")}
      statement={
        gettext(
          "Everyone in this organization has the same access to it. There are no roles and no permission levels."
        )
      }
    >
      <ul data-part="member-list" class="flex flex-col gap-ax-300">
        <%!-- Keep the card inside the `li` and the identity out of the row
              label. --%>
        <li
          :for={entry <- @members}
          data-part="member"
          data-membership-id={entry.membership.id}
          class="flex flex-col gap-ax-100"
        >
          <span data-part="member-identity" class={Type.at(:label)}>
            {member_identity(entry)}
          </span>

          <%!-- Label names what the button ends. --%>
          <SettingsCard.settings_card :if={removable?(entry, @current_user_id, @founder_id)}>
            <:row
              label={gettext("Access to this organization")}
              detail={removal_confirmation(entry, @confirming_removal_of)}
              unbuilt={false}
            >
              <%!-- The confirmation replaces the button; its warning is the
                    row's detail. --%>
              <div
                :if={@confirming_removal_of == entry.membership.id}
                data-part="member-remove-confirm"
                class="flex flex-wrap items-center gap-ax-75"
              >
                <Button.button
                  type="button"
                  variant="destructive"
                  size="sm"
                  phx-click="confirm_remove_member"
                  phx-value-membership-id={entry.membership.id}
                >
                  {gettext("End my access")}
                </Button.button>
                <Button.button
                  type="button"
                  variant="ghost"
                  size="sm"
                  phx-click="cancel_remove_member"
                >
                  {gettext("Keep my access")}
                </Button.button>
              </div>

              <Button.button
                :if={@confirming_removal_of != entry.membership.id}
                type="button"
                variant="ghost"
                size="sm"
                data-part="member-remove"
                phx-click="remove_member"
                phx-value-membership-id={entry.membership.id}
              >
                {remove_label(entry, @current_user_id)}
              </Button.button>
            </:row>
          </SettingsCard.settings_card>
        </li>
      </ul>

      <p
        :if={@members == []}
        data-part="member-list-empty"
        class={"#{Type.at(:body)} text-muted-foreground"}
      >
        {gettext("This organization has no members, which should not be possible from here.")}
      </p>

      <%!-- Own heading, not the card `title`, to carry its `data-part`. --%>
      <h3 data-part="invitations-heading" class={"#{Type.at(:label)} text-muted-foreground"}>
        {gettext("Invitations sent")}
      </h3>

      <SettingsCard.settings_card :if={@invitations != []}>
        <ul data-part="invitation-list" class="flex flex-col">
          <li
            :for={{invitation, index} <- Enum.with_index(@invitations)}
            data-part="invitation"
            data-invitation-id={invitation.id}
            class="flex flex-col"
          >
            <%!-- Vendored `Separator`; `mix design.lint` refuses `border-t`. --%>
            <Separator.separator :if={index > 0} />

            <%!-- An invitation has no control; the right column stays empty. --%>
            <SettingsCard.settings_row label={to_string(invitation.email)} />
          </li>
        </ul>
      </SettingsCard.settings_card>

      <p
        :if={@invitations == []}
        data-part="invitation-list-empty"
        class={"#{Type.at(:body)} text-muted-foreground"}
      >
        {gettext(
          "No invitation is outstanding. Everyone invited has either accepted or their invitation has expired."
        )}
      </p>

      <SettingsCard.settings_card>
        <%!-- The form wraps the whole row so field and button submit together. --%>
        <.form for={@invite_form} phx-submit="invite_member" id="organization-invite-form">
          <%!-- `label_for` makes the row label the field's `<label>`. --%>
          <SettingsCard.settings_row
            label={gettext("Invite by email address")}
            label_for="organization-invite-email"
          >
            <:control>
              <Input.input
                field={@invite_form[:email]}
                id="organization-invite-email"
                type="email"
                class={"h-auto w-64 min-w-0 max-w-full rounded-md border border-border px-ax-100 py-ax-75 #{Type.at(:body)}"}
              />
              <Button.button type="submit" size="sm" phx-disable-with={gettext("Sending…")}>
                {gettext("Send invitation")}
              </Button.button>
            </:control>
          </SettingsCard.settings_row>
        </.form>
      </SettingsCard.settings_card>

      <%!-- One `role="alert"` element for success and failure alike. --%>
      <p
        :if={@invite_notice}
        role="alert"
        data-part="invite-notice"
        data-kind={@invite_notice.kind}
        class={notice_class(@invite_notice.kind)}
      >
        {@invite_notice.text}
      </p>
    </SettingsCard.settings_section>
    """
  end

  @doc "A member as other members see them: an address, never a UUID."
  @spec member_identity(map()) :: String.t()
  def member_identity(%{user: nil}), do: gettext("This account is no longer readable")
  def member_identity(%{user: user}), do: to_string(user.email)

  @doc "The remove button's word; your own row says it removes you."
  @spec remove_label(map(), term()) :: String.t()
  def remove_label(%{membership: %{user_id: id}}, id), do: gettext("Remove yourself")
  def remove_label(_entry, _current_user_id), do: gettext("Remove")

  @doc false
  @spec removable?(map(), term(), term()) :: boolean()
  def removable?(%{membership: %{user_id: id}}, id, id), do: false
  def removable?(_entry, _current_user_id, _founder_id), do: true

  @doc "What removing this row costs, only while its confirmation is open."
  @spec removal_confirmation(map(), term()) :: String.t() | nil
  def removal_confirmation(%{membership: %{id: id}}, id) do
    gettext(
      "Your own access to this organization ends, and this page stops being reachable to you. Nothing you made is deleted."
    )
  end

  def removal_confirmation(_entry, _confirming_removal_of), do: nil

  defp notice_class(:sent), do: "#{Type.at(:body)} text-muted-foreground"
  defp notice_class(_other), do: "#{Type.at(:body)} text-on-destructive"
end
