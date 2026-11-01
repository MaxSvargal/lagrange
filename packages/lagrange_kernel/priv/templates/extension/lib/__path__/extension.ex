defmodule MyApp.Extension do
  @moduledoc "MyApp as a product registers it (spec namespace `MY_APP_CAPABILITY`)."
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: []

  @impl Lagrange.Extension
  def queues, do: []

  @impl Lagrange.Extension
  def crontab, do: []

  @impl Lagrange.Extension
  def ash_domains, do: []

  @impl Lagrange.Extension
  def provides, do: []

  @impl Lagrange.Extension
  def requires, do: []
end
