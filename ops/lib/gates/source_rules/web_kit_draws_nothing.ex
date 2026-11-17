defmodule Ops.Gates.SourceRules.WebKitDrawsNothing do
  @moduledoc """
  The web kit draws and words nothing (`web-shell/FR-444`): no `~H`, template
  or Gettext lookup under `packages/lagrange_web_kit/lib`, except an allowlist
  row naming the change that empties it or why the platform keeps it.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @lib "packages/lagrange_web_kit/lib"
  @draws ~r/~H["']|embed_templates|\b(?:d|n|dn|p|dp|pn|dpn)?gettext(?:_noop)?\(/
  @message "draws or words in the web kit; the product draws its own screens, or add an allowlist row " <>
             "naming the change that empties it (`web-shell/FR-444`)"

  @locale_package "ship-russian-translations-as-a-locale-package"
  @shared "shared: the platform's own sign-in, account and error screens every product serves"
  @fields "shared: the field primitives the platform's own screens draw with"

  @allowlist %{
    "#{@lib}/lagrange_web.ex" => @shared,
    "#{@lib}/lagrange_web/auth_overrides.ex" => @shared,
    "#{@lib}/lagrange_web/front_door_auth_overrides.ex" => @shared,
    "#{@lib}/lagrange_web/gettext.ex" => @shared,
    "#{@lib}/lagrange_web/auth/identity_form.ex" => @shared,
    "#{@lib}/lagrange_web/auth/refusal.ex" => @shared,
    "#{@lib}/lagrange_web/auth/reset_form.ex" => @shared,
    "#{@lib}/lagrange_web/auth/throttle.ex" => @shared,
    "#{@lib}/lagrange_web/components/layouts.ex" => @shared,
    "#{@lib}/lagrange_web/components/layouts/root.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/auth_controller.ex" => @shared,
    "#{@lib}/lagrange_web/controllers/confirmation_html.ex" => @shared,
    "#{@lib}/lagrange_web/controllers/confirmation_html/show.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/export_html.ex" => @shared,
    "#{@lib}/lagrange_web/controllers/export_html/unavailable.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/invitation_html.ex" => @shared,
    "#{@lib}/lagrange_web/controllers/invitation_html/show.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/invitation_html/unavailable.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/organization_html.ex" => @shared,
    "#{@lib}/lagrange_web/controllers/organization_html/index.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/organization_html/none.html.heex" => @shared,
    "#{@lib}/lagrange_web/controllers/organization_html/refused.html.heex" => @shared,
    "#{@lib}/lagrange_web/format.ex" => @shared,
    "#{@lib}/lagrange_web/live/locale_hook.ex" => @shared,
    "#{@lib}/lagrange_web/live/new_version_hook.ex" => @shared,
    "#{@lib}/lagrange_web/live/passkey_offer.ex" => @shared,
    "#{@lib}/lagrange_web/live/passkeys_live.ex" => @shared,
    "#{@lib}/lagrange_web/shell/core_components.ex" => @fields,
    "#{@lib}/lagrange_web/shell/draft.ex" => @fields,
    "#{@lib}/lagrange_web/shell/ui/button.ex" => @fields,
    "#{@lib}/lagrange_web/shell/ui/form.ex" => @fields,
    "#{@lib}/lagrange_web/shell/ui/input.ex" => @fields,
    "#{@lib}/lagrange_web/shell/ui/label.ex" => @fields,
    "#{@lib}/lagrange_web/shell/declarations.ex" => @locale_package
  }

  @impl true
  def rules do
    [
      only_in(
        "web_kit_draws_nothing",
        ["#{@lib}/**/*.ex"],
        code(re(@draws)),
        only(".ex"),
        @message,
        exact: true
      ),
      only_in("web_kit_templates", ["#{@lib}/**/*.heex"], re(~r/\S/), only(".heex"), @message,
        exact: true
      )
    ]
  end

  defp only(extension),
    do: Map.filter(@allowlist, fn {file, _} -> Path.extname(file) == extension end)

  @doc "The allowlist: each file the rule permits and why."
  def allowlist, do: @allowlist
end
