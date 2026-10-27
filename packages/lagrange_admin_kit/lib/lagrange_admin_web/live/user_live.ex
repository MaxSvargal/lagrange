defmodule LagrangeAdminWeb.UserLive do
  @moduledoc """
  `/users`: every person with an account, searchable by email, with the
  organizations they belong to and when they last signed in.

  Lock ends every open session and asks for a fresh code; unlock does not.
  Each row offers only the one that applies.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.UserLive.{Badges, Lock, Unlock}

  backpex do
    resource Lagrange.Accounts.User
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    load [:organization_names, :last_signed_in_at]
    singular_name "User"
    plural_name "Users"
    init_order %{by: :email, direction: :asc}

    fields do
      field :email do
        module Backpex.Fields.Text
        searchable(true)
        orderable(true)
      end

      field :organization_names do
        module Backpex.Fields.Text
        label "Organizations"
        render(&Badges.organizations/1)
      end

      field :last_signed_in_at do
        module Backpex.Fields.DateTime
        label "Last sign-in"
      end

      field :sign_in_locked_at do
        module Backpex.Fields.DateTime
        label "Sign-in"
        render(&Badges.lock/1)
      end
    end

    item_actions do
      action :lock_sign_in, Lock
      action :unlock_sign_in, Unlock
    end
  end

  @impl true
  def offer?(:lock_sign_in, %{sign_in_locked_at: at}), do: is_nil(at)
  def offer?(:unlock_sign_in, %{sign_in_locked_at: at}), do: not is_nil(at)
  def offer?(_action, _item), do: true
end
