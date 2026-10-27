defmodule Lagrange.Scope.Checks.Granted do
  @moduledoc """
  The scope's API grants include `grant:` (`api/FR-002`).

      authorize_if({Lagrange.Scope.Checks.Granted, grant: "runs:write"})

  A scope with no `:api_grants` in its context (a person in Studio, a
  worker) passes: grants narrow an API token, never a person.
  """
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: "the scope's API grants include #{Keyword.fetch!(opts, :grant)}"

  @impl true
  def match?(_actor, %{subject: %{context: context}}, opts), do: granted?(context, opts)
  def match?(_actor, _authorizer, _opts), do: false

  defp granted?(%{api_grants: grants}, opts) when is_list(grants),
    do: Keyword.fetch!(opts, :grant) in grants

  defp granted?(_context, _opts), do: true
end
