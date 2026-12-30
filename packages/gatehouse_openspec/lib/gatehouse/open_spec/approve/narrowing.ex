defmodule Gatehouse.OpenSpec.Approve.Narrowing do
  @moduledoc """
  Which covered narrowings stay the person's where `openspec:
  [orchestrator_narrows:]` is set (`verification/FR-1213`): those in an area
  the settings keep, by a `critical` SCR, near a tenant field, and those the
  change, its contracts and its SCRs say too little to judge.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Approve.Plan, Contract, Metadata, Scr, Tree}

  @radii ~w(contained coupled critical)

  @doc "Raises on an `orchestrator_narrows:` that is neither nil nor `[except: NAMES]`."
  @spec validate!(keyword()) :: keyword()
  def validate!(settings) do
    if valid?(settings[:orchestrator_narrows]) do
      settings
    else
      raise ArgumentError,
            "openspec: [orchestrator_narrows:] takes [except: [\"CAPABILITY or APP\", ...]], " <>
              "not #{inspect(settings[:orchestrator_narrows])}"
    end
  end

  defp valid?(nil), do: true
  defp valid?([]), do: true

  defp valid?(except: names) when is_list(names),
    do: Enum.all?(names, &(is_binary(&1) or (is_atom(&1) and &1 not in [nil, true, false])))

  defp valid?(_value), do: false

  @doc "Why the narrowing `plan` of `change` is the person's, each reason a clause that follows \"it\"."
  @spec kept(Path.t(), keyword(), Tree.change(), Plan.t()) :: [String.t()]
  def kept(root, settings, change, plan) do
    {unread, scenarios} = contracts(root, settings, change)

    capabilities =
      Enum.map(change.deltas, &elem(&1, 0)) ++
        for(%{id: id} <- scenarios, do: id |> String.split("/") |> hd())

    apps = for %{app: app} <- scenarios, app, do: app
    except = names(settings[:orchestrator_narrows][:except])

    unread ++
      if(capabilities == [], do: ["names no capability"], else: []) ++
      listed(capabilities, names(settings[:deep_capabilities]), "deep_capabilities:") ++
      listed(capabilities ++ apps, except, "orchestrator_narrows: [except:]") ++
      unrated(change) ++ Enum.flat_map(plan.scrs, &scr/1) ++ fields(settings, plan)
  end

  defp contracts(root, settings, change) do
    paths =
      for path <- ["contract.yaml" | List.wrap(settings[:proposed_contract])],
          file = Path.join([root, change.dir, path]),
          File.regular?(file),
          do: {path, Contract.parse(File.read!(file))}

    {for({path, {:error, _}} <- paths, do: "holds a #{path} that cannot be read"),
     for({_path, {:ok, contract}} <- paths, scenario <- contract.scenarios, do: scenario)}
  end

  defp listed(names, kept, setting) do
    for name <- Enum.uniq(names), name in kept, do: "touches #{name}, which `#{setting}` keeps"
  end

  defp unrated(change) do
    if Metadata.text(change.metadata, "blast_radius") in @radii,
      do: [],
      else: ["states no `blast_radius:`"]
  end

  defp scr({path, text}) do
    case Scr.radius(text) do
      nil -> ["narrows by #{path}, which states no one blast radius"]
      "critical" -> ["narrows by #{path}, whose blast radius is critical"]
      _radius -> []
    end
  end

  defp fields(settings, plan) do
    texts = plan.narrowed ++ Enum.map(plan.scrs, &elem(&1, 1))

    for field <- names(settings[:tenant_fields]),
        Enum.any?(texts, &(&1 =~ ~r/\b#{Regex.escape(field)}\b/)),
        do: "names the tenant field #{field}"
  end

  defp names(names), do: names |> List.wrap() |> Enum.map(&to_string/1)
end
