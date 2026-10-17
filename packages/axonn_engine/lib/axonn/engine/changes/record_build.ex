defmodule Axonn.Engine.Changes.RecordBuild do
  @moduledoc """
  Settles the render, clients and items a briefing chose, once
  (`design/FR-327`, `design/FR-332`), for the `settled_brief` artifact. A run
  whose settled brief already records a render keeps what it was first
  given; `web` is always among its clients.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    with render when not is_nil(render) <- Ash.Changeset.get_argument(changeset, :render),
         nil <- Axonn.Engine.run_facts(changeset.data, authorize?: false).render do
      changeset
      |> Ash.Changeset.set_argument(
        :clients,
        Enum.uniq([:web | Ash.Changeset.get_argument(changeset, :clients) || []])
      )
      |> Ash.Changeset.set_argument(:items, Ash.Changeset.get_argument(changeset, :items) || [])
    else
      _kept ->
        Enum.reduce([:render, :clients, :items], changeset, fn name, changeset ->
          Ash.Changeset.set_argument(changeset, name, nil)
        end)
    end
  end
end
