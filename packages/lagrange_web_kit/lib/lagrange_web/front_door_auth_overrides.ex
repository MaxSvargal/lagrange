defmodule LagrangeWeb.FrontDoorAuthOverrides do
  @moduledoc """
  The identity forms as the front door's panel draws them, listed ahead of
  `LagrangeWeb.AuthOverrides` by the product's `Live.HomeLive` only.

  Only layout changes from the standalone card; colours are the same role
  classes.

  Stacked fields with labels above, and the actions on one row at the foot:
  the secondary action at the start, the accent button at the end, sized to
  its label. The form is a wrapping flex row and the slot is
  `display: contents`, so fields take the full basis and the slot's children
  sit on the submit's line. `ml-auto` keeps the submit at the end when the
  slot is empty.
  """
  @moduledoc tier: :public
  use AshAuthentication.Phoenix.Overrides
  use Gettext, backend: LagrangeWeb.Gettext

  alias AshAuthentication.Phoenix.Components

  @form_class "flex flex-wrap items-center gap-x-ax-300 pt-ax-400"

  @submit_class """
  ml-auto inline-flex h-control-200 items-center justify-center whitespace-nowrap
  rounded-lg px-ax-400 text-sm font-medium
  ax-control ax-control-accent text-primary-foreground ax-transition ax-focus
  disabled:pointer-events-none disabled:opacity-50
  """

  @input_class LagrangeWeb.Shell.UI.Helpers.input_class()

  override Components.Password.SignInForm do
    set :form_class, @form_class
    set :slot_class, "contents"
  end

  override Components.Password.RegisterForm do
    set :form_class, @form_class
    set :slot_class, "contents"
    set :button_text, gettext_noop("Create account")
    set :disable_button_text, gettext_noop("Creating account ...")
  end

  override Components.Password.ResetForm do
    set :form_class, @form_class
    set :slot_class, "contents"
  end

  override Components.Password.Input do
    set :field_class, "mb-ax-400 basis-full"
    set :label_class, "mb-2 block text-sm leading-none font-medium text-foreground"
    set :input_class, @input_class
    set :input_class_with_error, @input_class <> " border-destructive"

    set :submit_class, @submit_class
    set :error_ul, "mt-ax-100 text-sm text-on-destructive"
  end
end
