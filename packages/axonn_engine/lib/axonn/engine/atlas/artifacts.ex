defmodule Axonn.Engine.Atlas.Artifacts do
  @moduledoc """
  The artifacts a pipeline's stages share, each with one author, and who
  proposes changes to or reads each, read from the pipeline's declaration
  (`agents/FR-278`, `agents/FR-400`, `admin-console/FR-025`).
  """

  alias Axonn.Engine.Pipeline.Info
  alias Axonn.Engine.Pipeline.Stage

  @type relation :: :author | :proposer | :reader
  @type declaration :: [{atom(), relation()}]

  @doc "The design lanes' job."
  @spec lanes_job() :: String.t()
  def lanes_job, do: "designs: what the pages look like"

  @doc """
  Each node's relations as the pipeline declares them: a stage's role
  authors what it `produces`, proposes what it `proposes` and reads what it
  `consumes`; a gate's `produces` is authored by `gate_node.(gate)`.
  """
  @spec declarations(module(), [Stage.t()], (atom() -> String.t())) ::
          [{String.t(), declaration()}]
  def declarations(pipeline, stages, gate_node) do
    roles =
      stages
      |> Enum.group_by(&Atom.to_string(&1.role))
      |> Enum.map(fn {role, rows} ->
        {role,
         Enum.uniq(
           for row <- rows,
               {key, relation} <- [produces: :author, proposes: :proposer, consumes: :reader],
               id <- Map.get(row, key, []),
               do: {id, relation}
         )}
      end)

    gates =
      for gate <- Info.gates(pipeline),
          id <- gate.produces,
          do: {gate_node.(gate.name), [{id, :author}]}

    roles ++ gates
  end

  @doc "The shared artifacts: the declared types some node relates to, in declaration order."
  @spec shared(module(), [{String.t(), declaration()}]) :: [map()]
  def shared(pipeline, declarations) do
    related =
      for {_owner, declared} <- declarations,
          {id, _relation} <- declared,
          into: MapSet.new(),
          do: id

    for artifact <- Info.artifacts(pipeline), MapSet.member?(related, artifact.name) do
      %{id: artifact.name, label: artifact.label || humanize(artifact.name)}
    end
  end

  @doc """
  Each shared artifact not named by exactly one author, as `{artifact, owners}`;
  `[]` when every artifact has one author.
  """
  @spec conflicts([map()], [{String.t(), declaration()}]) :: [{atom(), [String.t()]}]
  def conflicts(shared, declarations) do
    for %{id: id} <- shared,
        authors = owners(declarations, id, &(&1 == :author)),
        length(authors) != 1,
        do: {id, authors}
  end

  @doc "The shared artifacts with their author, proposers and readers; a proposed type is revised by the engine."
  @spec resolve([map()], [{String.t(), declaration()}]) :: [map()]
  def resolve(shared, declarations) do
    for %{id: id} = artifact <- shared do
      proposers = owners(declarations, id, &(&1 == :proposer))

      Map.merge(artifact, %{
        author: declarations |> owners(id, &(&1 == :author)) |> List.first(),
        proposers: proposers,
        readers: owners(declarations, id, &(&1 == :reader)),
        revised_by: if(proposers != [], do: "engine")
      })
    end
  end

  defp owners(declarations, id, relation?) do
    for {owner, declared} <- declarations,
        {^id, relation} <- declared,
        relation?.(relation),
        uniq: true,
        do: owner
  end

  defp humanize(name),
    do: name |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()
end
