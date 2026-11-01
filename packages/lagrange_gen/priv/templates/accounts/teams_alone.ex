defmodule MyApp.Accounts.Teams do
  @moduledoc "Organizations, which this application has none of: each person acts alone."

  def current(_user, _organization_id), do: nil

  def arrive(_user, _invitation, _new?), do: nil
end
