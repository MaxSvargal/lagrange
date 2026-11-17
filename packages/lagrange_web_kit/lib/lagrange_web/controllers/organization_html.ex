defmodule LagrangeWeb.OrganizationHTML do
  @moduledoc """
  The binding surface's three renderings.

  Each one carries a stable DOM id — `#no-organizations`, `#choose-organization`,
  `#binding-refused` — because `FR-023` and `SC-008` are about which of these a
  person *reaches*, and a test that distinguished them by prose would pass the
  moment the prose was reworded.

  There is no fourth rendering for "bound". Binding redirects; a page saying
  "you are now in an organization" would be a place to stop rather than the
  organization.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :html

  alias Lagrange.Accounts.OrganizationCreation
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Form
  alias LagrangeWeb.Shell.UI.Input

  embed_templates "organization_html/*"

  @doc """
  What a refused binding says to the person who hit it.

  Deliberately the same sentence for `:not_a_member` as for an organization
  that does not exist. The two are told apart in telemetry, where an operator
  needs them apart; they are not told apart here, because the difference
  between "this organization does not exist" and "you are not in it" is
  precisely what someone probing identifiers is trying to learn.

  The organization's own states are different: those are told to a member about
  their own organization, and `002` already decided they are stateable.
  """
  def refusal_message(state)
      when state in [:tenant_provisioning, :tenant_suspended, :tenant_offboarding],
      do: LagrangeWeb.Plugs.LoadScope.refusal_message(state)

  def refusal_message(:not_bound), do: gettext("No organization was named.")

  def refusal_message(:refused_by_product),
    do: gettext("This organization is not admitting you at the moment.")

  def refusal_message(:password_change_required),
    do: gettext("This organization asks you to set a new password before you continue.")

  def refusal_message(_other), do: gettext("That organization is not available to you.")

  @doc """
  The form that creates an organization (017 `FR-045`, `FR-046`).

  One component rendered by **all three** of this module's templates, so every
  page a person can land on without an organization to work in carries the same
  route out. `FR-046` names the empty state specifically; the other two each
  answer a question that would otherwise be a dead end:

    * `index.html.heex` — *I am in one organization and I want another.*
    * `refused.html.heex` — ⚠️ `FR-053`, and the one that matters most.
      An account whose only membership is to an organization that is
      provisioning, suspended or offboarding is sent here by `index/2` without
      choosing to, and without this component it arrives at a 503 with no form
      on it and no route forward of any kind.

  `#create-organization` is the stable id, matching `#no-organizations` and
  `#choose-organization`, and for the reason this module's moduledoc gives:
  `FR-046` is about which route a person can *reach*, and a test that found it
  by prose would pass the moment the prose was reworded.
  """
  attr :form, Phoenix.HTML.Form, required: true
  attr :error, :atom, default: nil

  def create_organization_form(assigns) do
    ~H"""
    <section class="mt-10 border-t border-border pt-8">
      <h2 class="text-lg font-medium">{gettext("Create an organization")}</h2>
      <p class="mt-1 text-sm text-muted-foreground">
        {gettext("You will be its first member, and this session will start working in it.")}
      </p>

      <.form for={@form} action={~p"/organizations"} method="post" id="create-organization">
        <%!--
          `maxlength` is a courtesy, not the bound. 017 `FR-054` is enforced in
          `Lagrange.Accounts.OrganizationCreation` and again as a constraint on the
          attribute, because an attribute a browser is asked to respect is one
          `curl` ignores.
        --%>
        <Form.form_item class="mt-4">
          <Form.form_label field={@form[:name]} error={@error != nil}>
            {gettext("Name")}
          </Form.form_label>
          <Input.input
            field={@form[:name]}
            type="text"
            required
            autocomplete="off"
            maxlength={OrganizationCreation.name_max_length()}
            aria-invalid={@error != nil}
            aria-describedby={@error && "organization-creation-error"}
          />
          <Form.form_message
            id="organization-creation-error"
            data-reason={@error}
            errors={if @error, do: [creation_error_message(@error)], else: []}
          />
        </Form.form_item>

        <Button.button type="submit" id="create-organization-submit" class="mt-4">
          {gettext("Create organization")}
        </Button.button>
      </.form>
    </section>
    """
  end

  @doc """
  What a refused creation says to the person who hit it.

  Unlike `refusal_message/1`, `:name_taken` *is* stated plainly. The two are not
  the same disclosure: a binding refusal is about an organization the person
  named by identifier and may know nothing about, whereas a name collision is
  about a string they just typed, and the only way to act on it is to be told
  which part of the form to change. The name is all that leaks, and it leaked
  from their own keyboard.
  """
  def creation_error_message(:name_taken),
    do: gettext("That name is already in use. Try another one.")

  def creation_error_message(:name_required),
    do: gettext("An organization needs a name.")

  # 017 `FR-054`. The bound is stated as a number, because "too long" without
  # one is not something a person can act on.
  def creation_error_message(:name_too_long),
    do:
      gettext("That name is too long. Use at most %{count} characters.",
        count: OrganizationCreation.name_max_length()
      )

  # ⚠️ Says what to do, not what was found: the refused characters (NUL,
  # zero-width joiner, bidi override) are invisible in the box.
  def creation_error_message(:name_invalid_characters),
    do: gettext("That name contains characters it may not. Try typing it again.")

  # 017 `FR-049`. The number is stated for the same reason the length is: an
  # account that has hit a bound and is not told what it is has been given a
  # dead end rather than a limit.
  def creation_error_message(:organization_limit_reached),
    do:
      gettext("This account has created as many organizations as it may (%{count}).",
        count: OrganizationCreation.organizations_per_account()
      )

  # ⚠️ Not "try again in a moment": a caller's own `:provisioning` organization
  # can take the full grace window, and understating the wait invites a reload
  # loop.
  def creation_error_message(:organization_provisioning),
    do:
      gettext(
        "That organization is still being prepared. Try again in a few minutes — it can take up to %{count} minutes.",
        count: div(Lagrange.Tenancy.provisioning_grace_seconds(), 60)
      )

  # ⚠️ The name is held by someone else's unfinished organization; "in use"
  # alone would be a dead end. `Lagrange.Tenancy.Workers.TenancyReconciler` is
  # what makes the second sentence true.
  def creation_error_message(:name_recovering),
    do:
      gettext(
        "That name belongs to an organization whose setup never finished. It frees itself automatically — try again in %{count} minutes.",
        count: Lagrange.Tenancy.stranded_sweep_minutes()
      )

  def creation_error_message(_other),
    do: gettext("That organization could not be created.")
end
