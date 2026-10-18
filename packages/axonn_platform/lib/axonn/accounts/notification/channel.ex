defmodule Axonn.Accounts.Notification.Channel do
  @moduledoc """
  The port every notification leaves through (`platform/FR-035`,
  `accounts/FR-042`). Its one adapter is mail,
  `Axonn.Accounts.Notification.Mail`.
  """

  @type action :: %{label: String.t(), path: String.t()}

  @callback deliver(message :: term(), description :: String.t(), opts :: [action: action()]) ::
              :ok

  @adapter Axonn.Accounts.Notification.Mail

  @doc """
  Delivers `message` through the adapter; `description` names it in the log
  when delivery fails. An `action:` is a label and a path on the release's
  host the adapter offers the person. Always returns `:ok`.
  """
  @spec deliver(term(), String.t(), action: action()) :: :ok
  def deliver(message, description, opts \\ []), do: @adapter.deliver(message, description, opts)
end
