defmodule Gatehouse.OpenSpec.GraphPlacement do
  @moduledoc """
  The placement pass of the graph check (`verification/FR-1345`, design D4):
  which side of the platform line each requirement a change adds or
  modifies belongs on. No word list of generic terms.

  * In a product (its `upstream` names the platform), a requirement that
    names a module, task or setting in the platform's namespaces, or that
    sits in a capability the platform's living specs own and the product's
    do not, is a blocking `generic` finding with the intake branch
    `intake/<product>/<change>` to move it to.
  * In the platform (its `placement: products`, else the basenames of its
    `consumer_roots`), a requirement that names a product as a whole word
    is a blocking `product` finding.

  The namespaces come from the platform's `openspec: placement:
  namespaces:`, else the four of the requirement.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{GraphCheck, Ids}
  alias Gatehouse.OpenSpec.GraphCheck.StaleDelta

  @namespaces ["Lagrange.", "Gatehouse.", "mix lagrange.", "mix gatehouse."]

  @doc "The placement findings of `change` under `root`."
  @spec findings(Path.t(), keyword(), map()) :: [GraphCheck.finding()]
  def findings(root, settings, change) do
    reqs = requirements(change)
    generic(root, settings, change, reqs) ++ product(settings, reqs)
  end

  # `{cap, id, text}` for each block a delta adds or modifies.
  defp requirements(change) do
    for {cap, _path, body} <- change.deltas,
        live = MapSet.new(Ids.anchor_ids(body)),
        {id, {_title, text}} <- StaleDelta.blocks(body),
        MapSet.member?(live, id),
        do: {cap, id, text}
  end

  # -- product side --------------------------------------------------------------

  defp generic(root, settings, change, reqs) do
    platforms = for dir <- settings[:upstream], do: Path.expand(dir, root)

    if platforms == [] do
      []
    else
      own = capabilities(root, settings[:root])

      owned =
        for p <- platforms,
            cap <- capabilities(p, "openspec"),
            cap not in own,
            into: MapSet.new(),
            do: cap

      names = Enum.flat_map(platforms, &namespaces/1) |> Enum.uniq()
      pattern = namespace_pattern(names)
      branch = "intake/#{name(root, settings)}/#{change.id}"

      for {cap, id, text} <- reqs,
          reason = generic_reason(cap, text, owned, pattern) do
        finding(
          "generic",
          id,
          "#{reason}; it belongs in the platform: move it to the intake branch #{branch}"
        )
      end
    end
  end

  defp generic_reason(cap, text, owned, pattern) do
    cond do
      match = Regex.run(pattern, text) ->
        "names the platform's #{String.trim(hd(match))}"

      MapSet.member?(owned, cap) ->
        "edits #{cap}, a capability the platform's specs own"

      true ->
        nil
    end
  end

  # A namespace followed by a word character: `Gatehouse.Config`,
  # `mix gatehouse.openspec`, never the bare word `gatehouse`.
  defp namespace_pattern(names) do
    alternatives = Enum.map_join(names, "|", &Regex.escape/1)
    Regex.compile!("(?<![\\w.])(?:#{alternatives})\\w[\\w.]*")
  end

  defp namespaces(platform) do
    file = Path.join(platform, ".gatehouse.exs")

    with true <- File.regular?(file),
         {config, _} <- Code.eval_file(file),
         names when is_list(names) and names != [] <-
           get_in(config, [:openspec, :placement, :namespaces]) do
      names
    else
      _ -> @namespaces
    end
  rescue
    _ -> @namespaces
  end

  defp capabilities(root, specs_root) do
    case File.ls(Path.join([root, specs_root, "specs"])) do
      {:ok, names} -> names
      _ -> []
    end
  end

  # The product's name: `placement: name`, else the directory holding the
  # repository's common git dir, so a worktree reads its repository's name.
  defp name(root, settings) do
    with nil <- settings[:placement][:name],
         {dir, 0} <-
           System.cmd("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"],
             cd: root,
             stderr_to_stdout: true
           ) do
      dir |> String.trim() |> Path.dirname() |> Path.basename()
    else
      name when is_binary(name) -> name
      _ -> Path.basename(root)
    end
  end

  # -- platform side -------------------------------------------------------------

  defp product(settings, reqs) do
    case products(settings) do
      [] ->
        []

      products ->
        for {_cap, id, text} <- reqs,
            named = Enum.filter(products, &named?(text, &1)),
            named != [] do
          finding(
            "product",
            id,
            "names the product #{Enum.join(named, ", ")}; a platform requirement serves every product"
          )
        end
    end
  end

  defp products(settings) do
    case settings[:placement][:products] do
      nil -> Enum.map(settings[:consumer_roots], &Path.basename/1)
      list -> list
    end
  end

  defp named?(text, product),
    do: Regex.match?(Regex.compile!("(?<![\\w-])#{Regex.escape(product)}(?![\\w-])", "i"), text)

  defp finding(kind, id, message),
    do: %{kind: kind, ids: [id], changes: [], blocking: true, message: message, commit: nil}
end
