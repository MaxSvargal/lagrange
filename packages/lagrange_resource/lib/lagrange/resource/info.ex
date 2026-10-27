defmodule Lagrange.Resource.Info do
  @moduledoc """
  Generated accessors for `Lagrange.Resource`'s sections.

  `tenant_isolation_isolated?/1` returns the declared `true`, `false` or
  `:by_check`, or `nil` when nothing was declared. `:by_check` is not a
  boolean: compare with `== true` rather than negating it.
  `tenant_isolation_reason/1` returns `{:ok, reason}` or `:error`.

  `tenant_content_key/1`, `tenant_content_from/1`,
  `tenant_content_removed_with/1`, `tenant_content_kept/1` and
  `tenant_content_unowned_rows/1` return `{:ok, value}`, or `:error` when the
  resource declares no such thing.
  """
  use Spark.InfoGenerator,
    extension: Lagrange.Resource,
    sections: [:tenant_isolation, :tenant_content]
end
