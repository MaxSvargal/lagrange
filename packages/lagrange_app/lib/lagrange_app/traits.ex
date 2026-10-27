defmodule LagrangeApp.Traits do
  @moduledoc "What the traits a generated application carries share at run time (`design/FR-372`, `design/FR-373`)."

  @doc "How a row names the person who wrote it: the actor's email, else nil for a visitor."
  def by(%{email: email}) when not is_nil(email), do: to_string(email)
  def by(%{user: user}), do: by(user)
  def by(_visitor), do: nil
end
