defmodule LagrangeWeb.Shell.Test.GatedHost do
  @moduledoc """
  `Host.Bare`, except that a conversation's read starts by sending
  `{:reading, pid, thread_id}` to the process configured under this
  module and waiting for `:read`. A read cancelled while it waits has run
  no query, so it cannot break the test's sandboxed connection.
  """
  @behaviour LagrangeWeb.Shell.Live.TranscriptPane.Host

  alias LagrangeWeb.Shell.Live.TranscriptPane.Host.Bare

  @impl true
  def revisions(scope, thread_id) do
    send(Lagrange.Config.get_env(:lagrange_web_kit, __MODULE__), {:reading, self(), thread_id})

    receive do
      :read -> Bare.revisions(scope, thread_id)
    end
  end

  @impl true
  defdelegate template(scope, thread_id, opts), to: Bare
  @impl true
  defdelegate directives(scope, thread_id, opts), to: Bare
  @impl true
  defdelegate design_names(socket), to: Bare
  @impl true
  defdelegate addressee_of(message), to: Bare
  @impl true
  defdelegate encode(addressee), to: Bare
  @impl true
  defdelegate label(addressee, names), to: Bare
  @impl true
  defdelegate answer(facts), to: Bare
  @impl true
  defdelegate answered_here(role), to: Bare
  @impl true
  defdelegate send_anyway(role), to: Bare
  @impl true
  defdelegate held_assets(scope, ids), to: Bare
  @impl true
  defdelegate follow(socket, run_id, delivered), to: Bare
end
