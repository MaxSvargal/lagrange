defmodule LagrangeConsoleWeb.Gettext do
  @moduledoc "The console's translations: English message ids, a catalogue per locale under `priv/gettext`."
  use Gettext.Backend, otp_app: :lagrange_console
end
