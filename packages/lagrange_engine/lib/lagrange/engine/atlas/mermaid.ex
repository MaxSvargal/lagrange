defmodule Lagrange.Engine.Atlas.Mermaid do
  @moduledoc """
  The atlas as a Mermaid `flowchart LR` (`agents/FR-278`, `agents/FR-297`,
  `admin-console/FR-037`): stages as nodes, gates as hexagons, the `map`
  step between the stage that starts it and the gate it feeds, and each
  node linked to its profile page, with the
  `layers:` asked for (`layers/0`).

  Colours are named as theme tokens, `var(--color-…)` and
  `tint(--color-…)`, which the admin's hook resolves against the page's
  theme before drawing.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Atlas

  @layers [:artifacts, :repairs, :findings, :profile]
  @default_layers [:artifacts, :repairs, :findings]

  @doc "The detailed view's layers, in the order the page offers them."
  @spec layers() :: [atom()]
  def layers, do: @layers

  @doc "The layers the detailed view draws when none are named."
  @spec default_layers() :: [atom()]
  def default_layers, do: @default_layers

  @doc "The Mermaid source for `atlas`."
  @spec render(Atlas.t(), keyword()) :: String.t()
  def render(%Atlas{} = atlas, opts \\ []) do
    atlas
    |> detailed(Keyword.get(opts, :layers, @default_layers))
    |> List.flatten()
    |> Enum.join("\n")
    |> Kernel.<>("\n")
  end

  defp detailed(atlas, layers) do
    on? = &(&1 in layers)

    [
      "flowchart LR",
      Enum.map(atlas.nodes, &node_line(&1, on?.(:profile))),
      gate_lines(atlas.edges),
      "  done([complete])",
      edge_lines(atlas, on?),
      if(on?.(:artifacts), do: artifact_lines(atlas.artifacts), else: []),
      link_lines(atlas.nodes),
      class_defs(),
      kind_lines(atlas, on?.(:artifacts)),
      if(on?.(:findings), do: finding_lines(atlas), else: [])
    ]
  end

  defp gate_label(gate), do: gate |> to_string() |> String.replace("_", " ")

  defp done_lines(%Atlas{stages: stages}) do
    for %{next: ":complete"} = row <- stages, uniq: true, do: "  #{node_id(row.id)} --> done"
  end

  defp class_defs do
    [
      "  classDef agent fill:var(--color-base-200),stroke:tint(--color-base-content, 0.35),color:var(--color-base-content),stroke-width:1px",
      "  classDef map fill:tint(--color-primary),stroke:var(--color-primary),color:var(--color-base-content),stroke-width:1.5px",
      "  classDef gate fill:tint(--color-warning),stroke:var(--color-warning),color:var(--color-base-content)",
      "  classDef artifact fill:tint(--color-secondary, 0.1),stroke:tint(--color-secondary, 0.6),color:var(--color-base-content)",
      "  classDef done fill:tint(--color-success),stroke:var(--color-success),color:var(--color-base-content),stroke-width:1.5px"
    ]
  end

  defp kind_lines(%Atlas{nodes: nodes} = atlas, artifacts?) do
    agents = for %{kind: :role} = node <- nodes, do: node.id
    mapped = for %{kind: :map} = node <- nodes, do: node.id

    [
      class_line(agents, "agent"),
      class_line(mapped, "map"),
      view_lines(atlas, artifacts?),
      class_line(["done"], "done")
    ]
  end

  defp view_lines(atlas, artifacts?) do
    gates = for %{gate: gate} <- atlas.edges, gate != nil, uniq: true, do: gate_id(gate)
    shown = if artifacts?, do: Enum.map(atlas.artifacts, &"art_#{&1.id}"), else: []
    [class_line(gates, "gate"), class_line(shown, "artifact")]
  end

  defp class_line([], _class), do: []
  defp class_line(ids, class), do: "  class #{Enum.join(ids, ",")} #{class}"

  defp node_line(%{kind: :map} = node, profile?) do
    skills = Enum.map_join(node.skills, ", ", & &1.name)

    [
      "  subgraph map [#{node.title}]",
      ~s(    #{node.id}[["#{node.label}<br/>#{skills}#{profile(node, profile?)}"]]),
      "  end"
    ]
  end

  defp node_line(%{passes: passes} = node, profile?) when length(passes) > 1 do
    names = Enum.map_join(passes, " / ", &to_string(&1.pass))
    ~s(  #{node.id}["#{node.label}<br/>#{names}#{profile(node, profile?)}"])
  end

  defp node_line(node, profile?),
    do: ~s(  #{node.id}["#{node.label}#{profile(node, profile?)}"])

  defp profile(_node, false), do: ""

  defp profile(%{profile: profile, tools: tools}, true) do
    platform = if tools == %{}, do: "", else: " · #{Enum.join(Enum.sort(Map.keys(tools)), ", ")}"

    "<br/>#{profile.tier} · #{profile.model || "unbound"}" <>
      "<br/>prompt #{profile.prompt}#{platform}"
  end

  defp gate_lines(edges) do
    for %{gate: gate} <- edges, gate != nil, uniq: true do
      ~s(  #{gate_id(gate)}{{"#{gate_label(gate)}"}})
    end
  end

  defp gate_id(gate), do: "gate_#{gate}"

  defp edge_lines(%Atlas{edges: edges, stages: stages}, on?) do
    fed_by_map = for %{kind: :map, gate: gate} <- edges, gate != nil, do: gate

    flows =
      for %{kind: kind} = edge <- edges, kind in [:handoff, :gate], uniq: true do
        cond do
          edge.gate in fed_by_map ->
            "  #{gate_id(edge.gate)} --> #{node_id(edge.to)}"

          edge.gate ->
            [
              "  #{node_id(edge.from)} --> #{gate_id(edge.gate)}",
              "  #{gate_id(edge.gate)} --> #{node_id(edge.to)}"
            ]

          true ->
            "  #{node_id(edge.from)} --> #{node_id(edge.to)}"
        end
      end

    mapped =
      for %{kind: :map} = edge <- edges, uniq: true do
        if edge.gate,
          do: "  #{edge.from} --> #{gate_id(edge.gate)}",
          else: "  #{node_id(edge.from)} -->|starts| #{edge.to}"
      end

    repairs =
      for %{kind: :repair} = edge <- edges, on?.(:repairs), uniq: true do
        "  #{node_id(edge.from)} -.->|repair| #{node_id(edge.to)}"
      end

    Enum.uniq(List.flatten(flows) ++ mapped ++ repairs ++ done_lines(%Atlas{stages: stages}))
  end

  defp artifact_lines(artifacts) do
    for artifact <- artifacts do
      revised = if artifact.revised_by, do: "<br/>revised by #{artifact.revised_by}", else: ""

      [
        ~s|  art_#{artifact.id}[("#{artifact.label}#{revised}")]|,
        if(artifact.author, do: "  #{artifact.author} -.->|authors| art_#{artifact.id}", else: [])
      ]
    end
  end

  defp link_lines(nodes) do
    for %{profile: %{subject: subject}} = node <- nodes do
      ~s(  click #{node.id} href "/agents/profiles/#{subject}" "#{node.label}: profile")
    end
  end

  defp node_id(stage_id), do: stage_id |> String.split(".") |> hd()

  defp finding_lines(%Atlas{findings: findings, nodes: nodes}) do
    ids = MapSet.new(nodes, & &1.id)

    marked =
      for severity <- [:error, :warning],
          %{severity: ^severity, node: node} <- findings,
          node in ids,
          uniq: true,
          do: {node, severity}

    marked = Enum.uniq_by(marked, &elem(&1, 0))

    [
      "  classDef error stroke:var(--color-error),stroke-width:3px",
      "  classDef warning stroke:var(--color-warning),stroke-width:2.5px"
      | for({node, severity} <- marked, do: "  class #{node} #{severity}")
    ]
  end
end
