defmodule Lagrange.ScopeTest do
  @moduledoc "Runs the examples of `Lagrange.Scope` (`verification/FR-1251`)."
  # protects: verification/FR-1251
  use ExUnit.Case, async: true

  doctest Lagrange.Scope, only: [system_opts: 1], tags: [subject: "Lagrange.Scope.system_opts/1"]
end
