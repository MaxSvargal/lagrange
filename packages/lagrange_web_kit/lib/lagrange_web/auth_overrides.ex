defmodule LagrangeWeb.AuthOverrides do
  @moduledoc """
  The sign-in, register, reset and sign-out screens, re-skinned onto
  `016`'s token system.

  Every `set` below replaces one string in
  `AshAuthentication.Phoenix.Overrides.Default`; no component is copied. The
  product's `Router` lists this module ahead of the library's default on every
  route that renders these screens. A forked component would be a second place
  a colour is decided, which `016` FR-005 forbids.

  Every value is a role (`bg-primary`, `text-muted-foreground`, `border-input`)
  that `app.css`'s `@theme inline` block resolves to an `--ax-*` token, never a
  literal palette step (FR-061d), so dark mode follows `tokens/theme.css`. The
  role pairs used are the ones `016`'s contrast suite measures.

  ⚠️ The library's banner fetches two images from `ash-hq.org`: it is off on
  both screens, and the `Components.Banner` override swaps them for a wordmark.
  """
  @moduledoc tier: :public
  use AshAuthentication.Phoenix.Overrides
  use Gettext, backend: LagrangeWeb.Gettext

  alias AshAuthentication.Phoenix.{
    Components,
    ResetLive,
    SignInLive,
    SignOutLive
  }

  @page_class "w-full"

  @card_class """
  w-full max-w-sm rounded-lg border border-border bg-card text-card-foreground
  p-6 shadow-xs
  """

  @heading_class "mb-4 text-xl font-bold tracking-tight text-foreground"

  # ⚠️ The same string `LagrangeWeb.Shell.UI.Button` produces for
  # `variant: "default"`: the sign-in button and every other are one control.
  @submit_class """
  inline-flex h-9 w-full items-center justify-center whitespace-nowrap
  rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground
  shadow-sm transition-colors hover:bg-primary/90 focus-visible:outline-hidden
  focus-visible:ring-1 focus-visible:ring-ring
  disabled:pointer-events-none disabled:opacity-50
  """

  override SignInLive do
    set :root_class, @page_class
  end

  override SignOutLive do
    set :root_class, @page_class
  end

  override ResetLive do
    set :root_class, @page_class
  end

  override Components.SignIn do
    set :root_class, @card_class
    set :strategy_class, "w-full"
    set :authentication_error_container_class, "text-center text-sm text-on-destructive"
    set :authentication_error_text_class, ""
    set :strategy_display_order, :forms_first
    # ⚠️ This setting stops the request; the `Components.Banner` override below is
    # the second line of defence.
    set :show_banner, false
  end

  override Components.Reset do
    set :root_class, @card_class
    set :strategy_class, "w-full"
    set :show_banner, false
  end

  override Components.Banner do
    set :root_class, "w-full flex justify-center py-2"
    set :href_class, "text-lg font-bold tracking-tight text-foreground"
    set :href_url, "/"
    # ⚠️ Both image URLs are `nil` on purpose: a third-party image request is
    # what `016` SC-005 forbids, and an empty string would still be a request.
    set :image_url, nil
    set :dark_image_url, nil
    set :image_class, nil
    set :dark_image_class, nil
    set :text_class, "text-lg font-bold tracking-tight text-foreground"
  end

  override Components.SignOut do
    set :root_class, @card_class
    set :h2_class, @heading_class
    set :h2_text, "Sign out"
    set :info_text, "Are you sure you want to sign out?"
    set :info_text_class, "mb-4 text-sm text-muted-foreground"
    set :form_class, nil
    set :button_text, "Sign out"
    set :button_class, @submit_class
  end

  override Components.Reset.Form do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :spacer_class, "py-1"
    set :button_text, gettext_noop("Change password")
    set :disable_button_text, gettext_noop("Changing password ...")
  end

  override Components.Password do
    set :root_class, "mt-2"

    set :interstitial_class,
        "mt-4 flex flex-row content-between justify-between text-sm font-medium"

    set :toggler_class,
        "flex-none px-2 first:pl-0 last:pr-0 text-on-primary underline-offset-4 hover:underline"

    set :sign_in_toggle_text, "Already have an account?"
    set :register_toggle_text, "Need an account?"
    set :reset_toggle_text, "Forgot your password?"
    set :show_first, :sign_in
    set :hide_class, "hidden"

    set :reset_form_module, LagrangeWeb.Auth.ResetForm
  end

  override Components.Password.SignInForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, gettext_noop("Sign in")
    set :disable_button_text, gettext_noop("Signing in ...")
  end

  override Components.Password.RegisterForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, gettext_noop("Register")
    set :disable_button_text, gettext_noop("Registering ...")
  end

  override Components.Password.ResetForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, gettext_noop("Send reset instructions")
    set :disable_button_text, gettext_noop("Sending ...")

    # ⚠️ `nil`: `LagrangeWeb.Auth.ResetForm` renders the real outcome inline, and a
    # flash would duplicate it.
    set :reset_flash_text, nil
  end

  override Components.Password.Input do
    set :field_class, "mt-2 mb-2"
    set :label_class, "mb-2 block text-sm leading-none font-medium text-foreground"
    set :input_class, LagrangeWeb.Shell.UI.Helpers.input_class()

    set :input_class_with_error,
        LagrangeWeb.Shell.UI.Helpers.input_class() <> " border-destructive"

    set :submit_class, @submit_class <> " mt-4 mb-4"
    set :password_input_label, "Password"
    set :password_confirmation_input_label, "Confirm password"
    set :identity_input_label, "Email"
    set :identity_input_placeholder, nil
    set :error_ul, "my-3 text-sm font-light text-on-destructive"
    set :error_li, nil
    set :input_debounce, 350
    set :remember_me_class, "mt-2 mb-2 flex items-center gap-2 text-foreground"
    set :remember_me_input_label, "Remember me"
    set :checkbox_class, "mr-2 rounded-sm border-input text-primary focus-visible:ring-ring"
    set :checkbox_label_class, "text-sm font-medium text-foreground"
  end

  override Components.HorizontalRule do
    set :root_class, "relative my-2"
    set :hr_outer_class, "absolute inset-0 flex items-center"
    set :hr_inner_class, "w-full border-t border-border"
    set :text_outer_class, "relative flex justify-center text-sm"
    set :text_inner_class, "bg-card px-2 font-medium text-muted-foreground"
    set :text, "or"
  end

  # ⚠️ Unused while `LagrangeWeb.Layouts.auth/1` renders the flash; kept for a
  # route that forgets `layout: @auth_layout`.
  override Components.Flash do
    # ⚠️ Status roles of the token bridge, not the default's `emerald` and `rose`
    # literals, which are illegible on a dark surface.
    set :message_class_info, """
    fixed top-2 right-2 z-50 mr-2 w-80 sm:w-96 rounded-lg p-3 text-sm
    bg-positive text-positive-foreground
    """

    set :message_class_error, """
    fixed top-2 right-2 z-50 mr-2 w-80 sm:w-96 rounded-lg p-3 text-sm
    bg-destructive text-destructive-foreground
    """
  end
end
