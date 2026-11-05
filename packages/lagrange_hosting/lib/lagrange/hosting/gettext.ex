defmodule Lagrange.Hosting.Gettext do
  @moduledoc """
  Hosting's own words, its mail text, translated from the package's
  `priv/gettext`. English is the source; the locale is Gettext's global one.

      use Gettext, backend: Lagrange.Hosting.Gettext
  """
  @moduledoc tier: :internal
  use Gettext.Backend,
    otp_app: :lagrange_hosting,
    priv: Path.expand("../../../priv/gettext", __DIR__)
end
