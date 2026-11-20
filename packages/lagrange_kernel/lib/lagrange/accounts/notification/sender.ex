defmodule Lagrange.Accounts.Notification.Sender do
  @moduledoc """
  What a subject's sender writes to be notified through
  `Lagrange.Accounts.Notification.notify/5`: `render/2` draws one
  notification for one person, once for every channel, and `readers/3`,
  when the sender has it, says which recipients may read what the
  notification is about (`accounts/FR-090`).

  A sender written before this behaviour exports only `deliver/2` and builds
  and sends its own mail; `notify/5` calls it per recipient, unchanged.
  """
  @moduledoc tier: :extension

  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.User

  @typedoc """
  One notification drawn for one person: the title every channel shows, the
  body, the action it opens, the case key that keeps one inbox entry per
  case, and a mail to send instead of the one drawn from the title and body.
  """
  @type rendered :: %{
          required(:title) => String.t(),
          optional(:body) => String.t(),
          optional(:action) => Channel.action(),
          optional(:case) => String.t(),
          optional(:mail) => Swoosh.Email.t()
        }

  @callback render(User.t(), facts :: map()) :: rendered()

  @callback readers([User.t()], tenant_id :: Ash.UUID.t(), subject_ref :: String.t() | nil) ::
              {:ok, [User.t()]} | {:error, term()}

  @optional_callbacks readers: 3
end
