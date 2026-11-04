defmodule LagrangeWeb.Shell.Live.RailPane do
  @moduledoc """
  The rail's slice: `rail_pending`, the groups `LagrangeWeb.Shell.Rail.Changes`
  is waiting to re-read. Pins are the browser's (`rail.pins`);
  the rail's navigation events stay with the live view, since they patch the
  address.
  """
  @moduledoc tier: :public
  alias LagrangeWeb.Shell.Rail.Changes

  def init(socket), do: Changes.init(socket)
end
