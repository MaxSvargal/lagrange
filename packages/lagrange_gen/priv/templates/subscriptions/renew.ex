defmodule MyApp.Billing.Renew do
  @moduledoc "The subscription's `:renew` action."

  use Ash.Resource.ManualUpdate

  @impl true
  def update(changeset, _opts, _context), do: MyApp.Billing.Subscriptions.renew(changeset.data)
end
