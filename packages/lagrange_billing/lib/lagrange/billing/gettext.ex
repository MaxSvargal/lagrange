defmodule Lagrange.Billing.Gettext do
  @moduledoc """
  Billing's own words, its mail text, translated from the package's
  `priv/gettext` (`billing/FR-029`). English is the source; the locale is
  Gettext's global one.

      use Gettext, backend: Lagrange.Billing.Gettext
  """
  @moduledoc tier: :internal
  use Gettext.Backend,
    otp_app: :lagrange_billing,
    priv: Path.expand("../../../priv/gettext", __DIR__)
end
