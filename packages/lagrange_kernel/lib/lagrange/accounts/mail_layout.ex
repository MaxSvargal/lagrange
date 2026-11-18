defmodule Lagrange.Accounts.MailLayout do
  @moduledoc """
  The one frame every product mail is drawn in: the brand, a title, the
  message, at most one button and a footer, as table markup with inline styles
  that mail clients render at any width, plus the plain-text part.

  The frame's own words and the mail provider's unsubscribe footer follow the
  mail's language, carried on the email as the `:global_language` provider
  option, which `Lagrange.Mailer.UnisenderGo` sends as the message's
  `global_language`.
  """
  @moduledoc tier: :public
  use Gettext, backend: Lagrange.Accounts.Gettext

  require Logger

  alias Lagrange.Accounts.Locale
  alias Swoosh.Email

  @font "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"
  @accent "#2459f0"

  @template """
  <!DOCTYPE html>
  <html lang="{{lang}}">
  <head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <title>{{title}}</title>
  </head>
  <body style="margin:0;padding:0;background:#0b0b0f;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#0b0b0f;">
  <tr><td align="center" style="padding:32px 16px;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;">
  <tr><td style="padding:0 4px 20px;font-family:#{@font};font-size:22px;font-weight:700;letter-spacing:-0.02em;color:#ffffff;">{{brand}}</td></tr>
  <tr><td style="background:#ffffff;border-radius:20px;padding:36px 32px;font-family:#{@font};font-size:16px;line-height:1.6;color:#3f3f46;">
  <h1 style="margin:0 0 16px;font-size:26px;line-height:1.25;font-weight:700;letter-spacing:-0.02em;color:#0b0b0f;">{{title}}</h1>
  {{body}}
  {{button}}
  </td></tr>
  <tr><td style="padding:20px 4px 0;font-family:#{@font};font-size:12px;line-height:1.5;color:#8b8b95;">{{footer}}</td></tr>
  </table>
  </td></tr>
  </table>
  </body>
  </html>
  """

  @typedoc "A button: its label and the absolute address it opens."
  @type action :: {String.t(), String.t()} | nil

  @doc "Marks `email` as written in `locale`, for the frame and the provider's footer."
  @spec put_language(Email.t(), Locale.t() | nil) :: Email.t()
  def put_language(%Email{} = email, locale),
    do:
      Email.put_provider_option(
        email,
        :global_language,
        Atom.to_string(locale || Locale.default())
      )

  @doc "The language `put_language/2` marked `email` with, or the default."
  @spec language(Email.t()) :: Locale.t()
  def language(%Email{provider_options: options}) do
    case Locale.match(Map.get(options, :global_language)) do
      {:ok, locale} -> locale
      _unknown -> Locale.default()
    end
  end

  @doc """
  Draws `email` in `locale`: `body` is trusted HTML (its senders escape what
  they interpolate), `action` the button.
  """
  @spec put(Email.t(), Locale.t(), String.t(), String.t(), action()) :: Email.t()
  def put(%Email{} = email, locale, title, body, action \\ nil) do
    Gettext.with_locale(Atom.to_string(locale || Locale.default()), fn ->
      email
      |> put_language(locale)
      |> Email.html_body(html(locale, title, body, action))
      |> Email.text_body(text(title, body, action))
    end)
  end

  @doc "`text` with the characters HTML reserves escaped."
  @spec escape(String.Chars.t()) :: String.t()
  def escape(text) do
    text
    |> to_string()
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end

  @doc """
  The built-in frame as a template: the placeholders `{{lang}}`, `{{brand}}`,
  `{{title}}`, `{{body}}`, `{{button}}`, `{{action_label}}`, `{{action_url}}`,
  `{{fallback}}` and `{{footer}}`. A product's stored template is written in
  the same placeholders.
  """
  @spec default_template() :: String.t()
  def default_template, do: @template

  @doc """
  Fills `template`'s placeholders for a mail in `locale`. Text placeholders are
  escaped; `{{body}}` is trusted HTML. An unknown placeholder renders empty.
  """
  @spec render(String.t(), Locale.t(), String.t(), String.t(), action()) :: String.t()
  def render(template, locale, title, body, action \\ nil) do
    Gettext.with_locale(Atom.to_string(locale || Locale.default()), fn ->
      values = values(locale, title, body, action)

      Regex.replace(~r/\{\{\s*(\w+)\s*\}\}/, template, fn _match, key ->
        Map.get(values, key, "")
      end)
    end)
  end

  defp values(locale, title, body, action) do
    {label, url} = action || {"", ""}

    %{
      "lang" => to_string(locale || Locale.default()),
      "brand" => escape(brand()),
      "title" => escape(title),
      "body" => body,
      "button" => button(action),
      "action_label" => escape(label),
      "action_url" => href(url),
      "fallback" => escape(fallback()),
      "footer" => escape(footer())
    }
  end

  defp html(locale, title, body, action),
    do: render(template(locale), locale, title, body, action)

  defp template(locale) do
    with provider when not is_nil(provider) <-
           Lagrange.Config.get_env(:lagrange_kernel, :mail_templates),
         {:ok, stored} when is_binary(stored) <- fetch(provider, locale),
         true <- valid?(stored) do
      stored
    else
      _none -> @template
    end
  end

  defp fetch(provider, locale) do
    provider.fetch(locale || Locale.default())
  rescue
    error ->
      Logger.warning("mail template was not read, the built-in one is used: #{inspect(error)}")
      :none
  catch
    kind, reason ->
      Logger.warning(
        "mail template was not read, the built-in one is used: #{inspect({kind, reason})}"
      )

      :none
  end

  defp valid?(stored) do
    ok? = Regex.match?(~r/\{\{\s*body\s*\}\}/, stored)

    unless ok?,
      do: Logger.warning("a stored mail template has no {{body}}, the built-in one is used")

    ok?
  end

  defp button(nil), do: ""

  defp button({label, url}) do
    """
    <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:24px 0 8px;">
    <tr><td style="border-radius:12px;background:#{@accent};"><a href="#{href(url)}" style="display:inline-block;padding:14px 28px;border-radius:12px;font-family:#{@font};font-size:16px;font-weight:600;color:#ffffff;text-decoration:none;">#{escape(label)}</a></td></tr>
    </table>
    <p style="margin:16px 0 0;font-size:13px;color:#71717a;">#{escape(fallback())}<br><span style="word-break:break-all;color:#3f3f46;">#{escape(url)}</span></p>
    """
  end

  defp href(url), do: url |> to_string() |> String.replace("\"", "%22")

  defp text(title, body, action) do
    [title, plain(body), text_action(action), footer()]
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n\n")
  end

  defp text_action(nil), do: ""
  defp text_action({label, url}), do: "#{label}: #{url}"

  defp plain(html) do
    html
    |> String.replace(~r/<br\s*\/?>/i, "\n")
    |> String.replace(~r{</p>\s*}i, "\n\n")
    |> String.replace(~r{<[^>]*>}, "")
    |> String.replace(~r{[ \t]*\n[ \t]*}, "\n")
    |> String.replace(~r{[ \t]+}, " ")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&quot;", "\"")
    |> String.replace("&amp;", "&")
    |> String.replace(~r/\n{3,}/, "\n\n")
    |> String.trim()
  end

  defp brand, do: Lagrange.Platform.Config.product_name()

  defp fallback,
    do: dgettext("mail", "If the button does not work, copy this address into your browser:")

  defp footer,
    do:
      dgettext("mail", "This is an automated message from %{brand}. There is no need to reply.",
        brand: brand()
      )
end
