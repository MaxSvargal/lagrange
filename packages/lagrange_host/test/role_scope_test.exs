defmodule LagrangeHost.RoleScopeTest do
  @moduledoc "`deployment/FR-094`: a role reads only names its own scope defines; a per-product role's defaults stay inside its include."
  use ExUnit.Case, async: true

  @packages Path.expand("../..", __DIR__)

  defp roles do
    for manifest <- Path.wildcard(Path.join(@packages, "*/priv/ansible/roles/roles.exs")),
        dir = Path.dirname(manifest),
        {data, _} = Code.eval_file(manifest),
        role <- Path.wildcard(Path.join(dir, "*")),
        File.dir?(role),
        into: %{},
        do: {Path.basename(role), %{dir: role, manifest: data}}
  end

  defp defined(dir) do
    for file <- Path.wildcard(Path.join(dir, "{defaults,vars}/**/*.yml")),
        {name, value} <- YamlElixir.read_from_file!(file) || %{},
        into: %{},
        do: {name, value}
  end

  defp text(dir, subdirs),
    do:
      Path.wildcard(Path.join(dir, "{#{Enum.join(subdirs, ",")}}/**/*"))
      |> Enum.filter(&File.regular?/1)
      |> Enum.map_join("\n", &File.read!/1)

  defp reads?(text, name),
    do:
      Regex.match?(
        ~r/\b#{name}\b(?!\s*:|\s*\|\s*default\b|\s+is\s+(?:not\s+)?defined)/,
        text
      )

  defp scopes(roles) do
    manifests = roles |> Map.values() |> Enum.map(& &1.manifest) |> Enum.uniq()

    parents =
      for m <- manifests,
          {parent, kids} <- Map.get(m, :parts, %{}),
          kid <- kids,
          into: %{},
          do: {kid, parent}

    private =
      MapSet.new(Enum.flat_map(manifests, &Map.get(&1, :products, [])) ++ Map.keys(parents))

    defs = Map.new(roles, fn {name, role} -> {name, defined(role.dir)} end)

    public =
      for {name, names} <- defs,
          name not in private,
          key <- Map.keys(names),
          into: MapSet.new(),
          do: key

    public =
      Enum.reduce(
        manifests,
        public,
        &MapSet.union(&2, MapSet.new(Map.keys(Map.get(&1, :vars, %{}))))
      )

    {private, parents, defs, public}
  end

  defp own(role, defs, parents, public) do
    names = Map.keys(defs[role]) ++ Map.keys(Map.get(defs, parents[role], %{}))
    MapSet.union(public, MapSet.new(names))
  end

  defp leaks(roles) do
    {private, parents, defs, public} = scopes(roles)
    owned = for p <- private, name <- Map.keys(Map.get(defs, p, %{})), do: {name, p}

    for {role, %{dir: dir}} <- roles,
        tasks = text(dir, ~w(tasks handlers)),
        included =
          Regex.scan(~r/include_role:\s*\n\s+name:\s*["']?(\w+)/, tasks, capture: :all_but_first)
          |> List.flatten(),
        local =
          Regex.scan(~r/(?:register|loop_var):\s*["']?(\w+)|^\s*-?\s*(\w+):/m, tasks,
            capture: :all_but_first
          )
          |> List.flatten()
          |> MapSet.new(),
        scope = own(role, defs, parents, public) |> MapSet.union(local),
        {file, body, seen} <- sources(dir, tasks, scope, included, defs),
        {name, owner} <- owned,
        owner != role and parents[role] != owner,
        name not in seen,
        reads?(body, name),
        uniq: true,
        do: "#{role} (#{file}) reads #{name}, which only the #{owner} role's defaults define"
  end

  defp sources(dir, tasks, scope, included, defs) do
    own = [
      {"tasks or defaults", text(dir, ~w(tasks handlers defaults vars meta)), scope}
    ]

    templates =
      for path <- Path.wildcard(Path.join(dir, "templates/**/*")), File.regular?(path) do
        file = Path.basename(path)

        seen =
          if Regex.match?(~r/src:\s*["']?#{Regex.escape(file)}/, tasks),
            do: scope,
            else:
              Enum.reduce(
                included,
                scope,
                &MapSet.union(&2, MapSet.new(Map.keys(Map.get(defs, &1, %{}))))
              )

        {"templates/" <> file, File.read!(path), seen}
      end

    own ++ templates
  end

  describe "deployment/FR-094/S1" do
    @describetag scenario: "deployment/FR-094/S1"

    @tag subject: "deployment/FR-094/S1"
    test "no role reads a name that only a per-product role's private defaults define" do
      assert leaks(roles()) == []
    end

    @tag subject: "deployment/FR-094/S1"
    test "a name several roles' defaults define carries one definition" do
      defs = Enum.map(roles(), fn {name, role} -> {name, defined(role.dir)} end)

      split =
        for {key, values} <-
              Enum.group_by(
                Enum.flat_map(defs, fn {role, names} ->
                  Enum.map(names, fn {k, v} -> {k, {role, v}} end)
                end),
                &elem(&1, 0),
                &elem(&1, 1)
              ),
            values |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length() > 1,
            do: {key, Enum.map(values, &elem(&1, 0))}

      assert split == []
    end
  end
end
