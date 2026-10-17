defmodule Axonn.Accounts.Notification.Channel do
  @moduledoc """
  The port every notification leaves through (`platform/FR-035`). Its one
  adapter is mail, `Axonn.Accounts.Notification.Mail`.
  """

  @callback deliver(message :: term(), description :: String.t()) :: :ok

  @adapter Axonn.Accounts.Notification.Mail

  @doc """
  Delivers `message` through the adapter; `description` names it in the log
  when delivery fails. Always returns `:ok`.
  """
  @spec deliver(term(), String.t()) :: :ok
  def deliver(message, description), do: @adapter.deliver(message, description)
end
