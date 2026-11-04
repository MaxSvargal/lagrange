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

  alias Lagrange.Accounts.Locale
  alias Swoosh.Email

  @font "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"
  @accent "#2459f0"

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
    email
    |> put_language(locale)
    |> Email.html_body(html(locale, title, body, action))
    |> Email.text_body(text(locale, title, body, action))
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

  defp html(locale, title, body, action) do
    """
    <!DOCTYPE html>
    <html lang="#{locale}">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="color-scheme" content="light">
    <title>#{escape(title)}</title>
    </head>
    <body style="margin:0;padding:0;background:#f4f4f5;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#f4f4f5;">
    <tr><td align="center" style="padding:32px 16px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;">
    <tr><td style="padding:0 4px 20px;font-family:#{@font};font-size:20px;font-weight:700;letter-spacing:-0.02em;color:#18181b;">#{escape(brand())}</td></tr>
    <tr><td style="background:#ffffff;border:1px solid #e4e4e7;border-radius:16px;padding:32px 28px;font-family:#{@font};font-size:15px;line-height:1.6;color:#3f3f46;">
    <h1 style="margin:0 0 16px;font-size:22px;line-height:1.3;font-weight:600;color:#18181b;">#{escape(title)}</h1>
    #{body}
    #{button(locale, action)}
    </td></tr>
    <tr><td style="padding:20px 4px 0;font-family:#{@font};font-size:12px;line-height:1.5;color:#71717a;">#{escape(footer(locale))}</td></tr>
    </table>
    </td></tr>
    </table>
    </body>
    </html>
    """
  end

  defp button(_locale, nil), do: ""

  defp button(locale, {label, url}) do
    """
    <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:24px 0 8px;">
    <tr><td style="border-radius:10px;background:#{@accent};"><a href="#{href(url)}" style="display:inline-block;padding:12px 22px;border-radius:10px;font-family:#{@font};font-size:15px;font-weight:600;color:#ffffff;text-decoration:none;">#{escape(label)}</a></td></tr>
    </table>
    <p style="margin:16px 0 0;font-size:13px;color:#71717a;">#{escape(fallback(locale))}<br><span style="word-break:break-all;color:#3f3f46;">#{escape(url)}</span></p>
    """
  end

  defp href(url), do: url |> to_string() |> String.replace("\"", "%22")

  defp text(locale, title, body, action) do
    [title, plain(body), text_action(action), footer(locale)]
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

  defp fallback(:ru), do: "Если кнопка не открывается, скопируйте этот адрес в браузер:"
  defp fallback(_en), do: "If the button does not work, copy this address into your browser:"

  defp footer(:ru), do: "Это автоматическое письмо от #{brand()}. Отвечать на него не нужно."
  defp footer(_en), do: "This is an automated message from #{brand()}. There is no need to reply."
end
