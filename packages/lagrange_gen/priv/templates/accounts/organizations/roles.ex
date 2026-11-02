defmodule MyApp.Accounts.Roles do
  @moduledoc """
  What each role may run, from the plan's matrix. The
  resources' policies enforce it; a page reads it only to hide what a
  person could not run.
  """

  @matrix MY_APP_MATRIX
  @scoped MY_APP_SCOPED

  def names, do: MY_APP_NAMES

  def allowed?(%{role: role}, operation), do: allowed?(role, operation)

  def allowed?(role, operation) do
    not Enum.member?(@scoped, operation) or
      case Map.get(@matrix, role) do
        :all -> true
        nil -> false
        slugs -> operation in slugs
      end
  end
end
