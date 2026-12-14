defmodule LagrangeWeb.Experiments.Plug do
  @moduledoc "Reads the `_lg_xp` cookie and the `ab_`/`ff_` query parameters of a request; resolves no key by itself (`web-shell/FR-1951`)."
  @moduledoc tier: :internal, facade: "LagrangeWeb.Experiments"
  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts), do: LagrangeWeb.Experiments.prepare(conn)
end
