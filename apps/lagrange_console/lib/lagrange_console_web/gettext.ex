defmodule LagrangeConsoleWeb.Gettext do
  @moduledoc "The console's words in English and Russian (`monitoring-console/FR-029`): English msgids, `priv/gettext/ru`."
  use Gettext.Backend, otp_app: :lagrange_console
end
