defmodule LagrangeConsoleWeb.Gettext do
  @moduledoc """
  The console's words in English and Russian (`monitoring-console/FR-029`):
  English msgids, `priv/gettext/ru`. A msgid the Russian catalogue lacks
  emits `[:lagrange_console, :gettext, :missing]`.
  """
  use Gettext.Backend, otp_app: :lagrange_console

  @missing [:lagrange_console, :gettext, :missing]

  @impl Gettext.Backend
  def handle_missing_translation(locale, domain, msgctxt, msgid, bindings) do
    missing(locale, msgctxt, msgid)
    super(locale, domain, msgctxt, msgid, bindings)
  end

  @impl Gettext.Backend
  def handle_missing_plural_translation(locale, domain, msgctxt, msgid, plural, n, bindings) do
    missing(locale, msgctxt, msgid)
    super(locale, domain, msgctxt, msgid, plural, n, bindings)
  end

  defp missing("en", _msgctxt, _msgid), do: :ok

  defp missing(locale, msgctxt, msgid),
    do:
      :telemetry.execute(@missing, %{count: 1}, %{locale: locale, msgctxt: msgctxt, msgid: msgid})
end
