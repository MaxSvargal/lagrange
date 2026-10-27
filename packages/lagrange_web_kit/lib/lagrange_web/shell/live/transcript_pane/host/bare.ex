defmodule LagrangeWeb.Shell.Live.TranscriptPane.Host.Bare do
  @moduledoc "A host with no product behind it: no template, no steers, no revisions."
  @moduledoc tier: :internal
  @behaviour LagrangeWeb.Shell.Live.TranscriptPane.Host

  @impl true
  def template(_scope, _thread_id, _opts), do: nil
  @impl true
  def directives(_scope, _thread_id, _opts), do: []
  @impl true
  def revisions(_scope, _thread_id), do: []
  @impl true
  def design_names(_socket), do: %{}
  @impl true
  def addressee_of(message), do: Map.get(message, :addressee_kind)
  @impl true
  def encode(addressee), do: to_string(addressee)
  @impl true
  def label({:role, _run_id, role}, _names), do: "the #{role}"
  def label(addressee, _names), do: to_string(addressee)
  @impl true
  def answer(_facts), do: []
  @impl true
  def answered_here(role), do: "Answered here, not sent to the #{role}."
  @impl true
  def send_anyway(role), do: "Send to the #{role} anyway"
  @impl true
  def held_assets(_scope, ids), do: ids
  @impl true
  def follow(socket, _run_id, _delivered), do: socket
end
