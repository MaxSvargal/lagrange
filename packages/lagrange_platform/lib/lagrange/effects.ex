defmodule Lagrange.Effects do
  @moduledoc """
  `Lagrange.Outbox` under its old name for one pin (`platform/FR-021`): an
  empty domain, so a product's `ash_domains` that still lists it boots, and
  the outbox's code interface, delegated.
  """
  @moduledoc deprecated: "Use Lagrange.Outbox. Removed after 2026-12-31."
  use Lagrange.Domain,
    ash: [validate_config_inclusion?: false],
    boundary: [check: [in: false, out: false]]

  @delegated ~w(list_runs list_runs! get_run get_run! retry_run retry_run! discard_run discard_run!)a

  for {name, arity} <- Lagrange.Outbox.__info__(:functions), name in @delegated do
    args = Macro.generate_arguments(arity, __MODULE__)
    @deprecated "Use Lagrange.Outbox.#{name}/#{arity}. Removed after 2026-12-31."
    defdelegate unquote(name)(unquote_splicing(args)), to: Lagrange.Outbox
  end
end
