defmodule LagrangeAdminWeb.EffectRunLive do
  @moduledoc """
  `/effects`: every recorded effect run, filterable by state
  (`platform/FR-021`). A run that keeps failing shows its attempts and last
  error; `Retry` makes it pending again with a fresh attempt budget, and
  `Discard` stops it.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.EffectRunLive.{Discard, Retry}
  alias LagrangeAdminWeb.Filters.OneOf

  backpex do
    resource Lagrange.Effects.Run
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Effect run"
    plural_name "Effect runs"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :inserted_at do
        label "Recorded"
      end

      field :effect
      field :key
      field :state
      field :attempts

      field :last_error do
        module Backpex.Fields.Text
        label "Last error"
      end

      field :resource do
        module Backpex.Fields.Text
        only([:show])
      end

      field :action do
        module Backpex.Fields.Text
        only([:show])
      end

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&LagrangeAdminWeb.Links.tenant/1)
      end

      field :completed_at do
        label "Done"
        only([:show])
      end
    end

    filters do
      filter :state do
        module OneOf
      end
    end

    item_actions do
      action :retry, Retry
      action :discard, Discard
    end
  end

  @impl true
  def offer?(:retry, %{state: state}), do: state in [:retrying, :discarded]
  def offer?(:discard, %{state: state}), do: state in [:pending, :retrying]
  def offer?(_action, _item), do: true
end
