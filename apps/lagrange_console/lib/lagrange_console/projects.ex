defmodule LagrangeConsole.Projects do
  @moduledoc "The repositories the console shows (`monitoring-console/FR-010`): `:hide_lagrange`, on unless set false, leaves lagrange out."

  @doc "The repositories the console leaves out."
  @spec hidden() :: [String.t()]
  def hidden,
    do:
      if(Application.get_env(:lagrange_console, :hide_lagrange, true), do: ["lagrange"], else: [])

  @doc "Whether a record of `repo` belongs to `scope`; `nil` is every repository not hidden."
  @spec in?(String.t() | nil, String.t() | nil) :: boolean()
  def in?(nil, repo), do: repo not in hidden()
  def in?(scope, repo), do: repo == scope

  @doc "The `scope` as the observability store's repository filter."
  @spec query(String.t() | nil) :: String.t() | {:except, [String.t()]}
  def query(nil), do: {:except, hidden()}
  def query(scope), do: scope

  @doc "`repos` without the hidden ones."
  @spec visible([String.t()]) :: [String.t()]
  def visible(repos), do: repos -- hidden()
end
