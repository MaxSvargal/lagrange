defmodule LagrangeWeb.AuthOverrides do
  @moduledoc """
  The sign-in, register, reset and sign-out screens, re-skinned onto
  `016`'s token system.

  ## Overrides, never a fork

  Every `set` below replaces one string in
  `AshAuthentication.Phoenix.Overrides.Default`. No component is copied, no
  markup is reimplemented, and the product's `Router` already lists this module ahead
  of the library's default on every route that renders these screens — so this
  file is the whole change. A forked component would be a second place a colour
  is decided, which `016` FR-005 forbids outright.

  ## Why the library's defaults could not simply be left alone

  Three separate reasons, and only the first is cosmetic.

  1. **They are outside the token system.** `bg-blue-500`, `text-gray-900`,
     `border-gray-300` are literal palette steps. `016` FR-005 makes the token
     layer the only place a colour is decided and FR-061d closes the value
     space; a literal is outside it by construction. Every value below is a
     *role* — `bg-primary`, `text-muted-foreground`, `border-input` — which
     `app.css`'s `@theme inline` block resolves to an `--ax-*` token and
     nowhere else.

  2. **Their dark mode is a second palette.** The defaults pair each light
     literal with a `dark:` one, so the dark sign-in page would be decided
     here rather than by `tokens/theme.css`, and would drift from the
     application around it. Role classes have no appearance of their own and
     follow the dark token block for free.

  3. ⚠️ **The banner fetches two images from a third-party origin**
     (`ash-hq.org`). It is off on both screens, and the `Components.Banner`
     override swaps the URLs for a wordmark in case a banner returns.

  ## Contrast

  The role pairs used here (`primary`/`primary-foreground`,
  `background`/`foreground`, `card`/`card-foreground`,
  `destructive`/`destructive-foreground`) are the pairs `016`'s contrast suite
  already measures, in both appearances. Reaching for a hand-picked value would
  step outside what that suite covers, which is the second reason these are
  roles and not shades.
  """
  use AshAuthentication.Phoenix.Overrides

  alias AshAuthentication.Phoenix.{
    Components,
    ResetLive,
    SignInLive,
    SignOutLive
  }

  # The LiveView root. `LagrangeWeb.Layouts.auth/1` owns the centred column,
  # because the flash renders above the card and a LiveView cannot render
  # outside its own root; these roots just fill that column.
  @page_class "w-full"

  # The card. `016`'s own surfaces are raised-with-a-border rather than
  # shadowed, which is what `--ax-color-surface-raised` and `--ax-color-border`
  # express; `rounded-lg` resolves to the token sheet's radius ramp.
  @card_class """
  w-full max-w-sm rounded-lg border border-border bg-card text-card-foreground
  p-6 shadow-xs
  """

  # Headings on the forms. The default made these `text-2xl font-bold`; the
  # token sheet's type ramp is what `text-xl` resolves against here.
  @heading_class "mb-4 text-xl font-bold tracking-tight text-foreground"

  # The primary action. Deliberately the same string
  # `LagrangeWeb.Shell.UI.Button` produces for `variant: "default"` --
  # height, radius, focus ring and all -- so the sign-in button and every other
  # button in the product are one control with one appearance rather than two
  # that happen to look alike today.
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
    # See the moduledoc, reason 3. This is the setting that stops the request;
    # the `Components.Banner` override below is the second line of defence.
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

    set :text,
        Application.compile_env(
          :lagrange_kernel,
          [Lagrange.Platform, :product_name],
          Application.compile_env(:lagrange_platform, [Lagrange.Platform, :product_name])
        )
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
    set :button_text, "Change password"
    set :disable_button_text, "Changing password ..."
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

    # The reset form is ours, not the library's. The library's answers every
    # submission with one flash because the action behind it answers every
    # submission with `:ok`; ours reports whether the address is registered and
    # whether the provider accepted the message. See `LagrangeWeb.Auth.ResetForm`
    # -- including the enumeration warning in its moduledoc.
    set :reset_form_module, LagrangeWeb.Auth.ResetForm
  end

  override Components.Password.SignInForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, "Sign in"
    set :disable_button_text, "Signing in ..."
  end

  override Components.Password.RegisterForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, "Register"
    set :disable_button_text, "Registering ..."
  end

  override Components.Password.ResetForm do
    set :root_class, nil
    set :label_class, @heading_class
    set :form_class, nil
    set :slot_class, "my-4"
    set :button_text, "Send reset instructions"
    set :disable_button_text, "Sending ..."

    # ⚠️ `nil`: `LagrangeWeb.Auth.ResetForm` renders the real outcome ("sent" vs
    # "no such address", told apart on purpose) inline; a flash would duplicate
    # it. A single anti-enumeration answer would change that module instead.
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

  # ⚠️ Unused while `LagrangeWeb.Layouts.auth/1` renders the flash. Kept so a route
  # that forgets `layout: @auth_layout` still shows a legible, token-coloured
  # message.
  override Components.Flash do
    # `positive` and `destructive` are two of the four status roles the token
    # bridge exposes. The library's default reaches for `emerald` and `rose`,
    # which are literals and, being fixed light-mode tints, illegible on a dark
    # surface.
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
