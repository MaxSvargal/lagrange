defmodule Lagrange.Accounts.Event.LockKey do
  @moduledoc "The `ash_events` insert lock of an identity event: its subject record's, not the whole log's (`accounts/FR-020`)."
  @moduledoc tier: :internal
  use AshEvents.AdvisoryLockKeyGenerator

  @impl true
  def generate_key!(changeset, _default) do
    subject =
      for key <- Ash.Resource.Info.primary_key(changeset.resource),
          do: Ash.Changeset.get_attribute(changeset, key)

    subject = if nil in subject, do: make_ref(), else: subject
    :erlang.phash2({changeset.resource, subject}, 4_294_967_296)
  end
end
