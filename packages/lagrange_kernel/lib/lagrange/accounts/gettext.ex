defmodule Lagrange.Accounts.Gettext do
  @moduledoc """
  The kernel's own words, its mail text and each language's name, translated
  from the kernel's `priv/gettext` (`accounts/FR-010`). English is the source;
  the locale is Gettext's global one.

      use Gettext, backend: Lagrange.Accounts.Gettext
  """
  @moduledoc tier: :internal
  use Gettext.Backend,
    otp_app: :lagrange_kernel,
    priv: Path.expand("../../../priv/gettext", __DIR__)
end
