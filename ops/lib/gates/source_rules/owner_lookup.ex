defmodule Ops.Gates.SourceRules.OwnerLookup do
  @moduledoc """
  The test owner is looked up in one place, compiled for `:test` only
  (`testing/FR-029`), and the product's data case is a declaration over the
  framework core (`testing/FR-030`).
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [seam: 1]

  @owner "packages/lagrange_resource/lib/lagrange/owner.ex"
  @data_case "apps/axonn/test/support/data_case.ex"
  @scan "{apps,packages}/*/lib/**/*.ex"
  @data_case_logic ~w(Ecto.Adapters.SQL.Sandbox start_owner TRUNCATE pg_tables drain stop_children)

  @impl true
  def rules do
    [
      only_in(
        "owner_lookup_confined",
        @scan,
        text([~s(:"$callers"), ~s(:"$ancestors")]),
        seam("owner_lookup_confined"),
        "walks $callers or $ancestors; read the test owner through Lagrange.Owner.lookup/0"
      ),
      rule("owner_lookup_test_only", &test_only/1),
      rule("data_case_declaration", &data_case/1)
    ]
  end

  @doc "The findings of `owner_lookup_test_only` over `root`."
  def test_only(root) do
    case File.read(Path.join(root, @owner)) do
      {:ok, source} ->
        {prod, test} = branches(source)

        own =
          [
            test == [] && "the owner lookup has no `if Mix.env() == :test` branch",
            mentions?(prod, [:"$ancestors", :ets]) && "the :prod branch walks owners",
            !returns_nil?(prod, :lookup) && "the :prod lookup/0 is not nil"
          ]
          |> Enum.filter(& &1)
          |> Enum.map(&%{file: @owner, line: nil, message: &1})

        own ++
          for rel <- files(root, @scan),
              rel != @owner,
              {outside, _inside} = branches(File.read!(Path.join(root, rel))),
              mentions?(outside, [{:Owner, :lookup}, :axonn_owner]),
              do: %{file: rel, line: nil, message: "reads the owner outside `Mix.env() == :test`"}

      {:error, _} ->
        [%{file: @owner, line: nil, message: "no owner lookup"}]
    end
  end

  @doc "The findings of `data_case_declaration` over `root`."
  def data_case(root) do
    source = File.read!(Path.join(root, @data_case))

    missing =
      for {wanted, label} <- [
            {~r/use LagrangeTestKit\.DataCase/, "does not use LagrangeTestKit.DataCase"},
            {~r/repo: Axonn\.Repo/, "names no repo: Axonn.Repo"},
            {~r/keep_tables: ~w\(design_skills design_gallery_settings\)/,
             "keeps other tables than design_skills and design_gallery_settings"}
          ],
          not Regex.match?(wanted, source),
          do: label

    held = for logic <- @data_case_logic, source =~ logic, do: "holds `#{logic}`"

    for message <- missing ++ held, do: %{file: @data_case, line: nil, message: message}
  end

  defp branches(source) do
    source
    |> Code.string_to_quoted!()
    |> Macro.prewalk([], fn
      {:if, _, [condition, clauses]} = node, inside when is_list(clauses) ->
        if test_env?(condition),
          do: {Keyword.get(clauses, :else), [Keyword.get(clauses, :do) | inside]},
          else: {node, inside}

      node, inside ->
        {node, inside}
    end)
  end

  defp test_env?({:==, _, [{{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, []}, :test]}), do: true
  defp test_env?({:and, _, [left, _right]}), do: test_env?(left)
  defp test_env?(_condition), do: false

  defp mentions?(ast, needles) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        node, true ->
          {node, true}

        {{:., _, [{:__aliases__, _, aliases}, function]}, _, _} = node, false ->
          {node, {List.last(aliases), function} in needles}

        atom, false when is_atom(atom) ->
          {atom, atom in needles}

        binary, false when is_binary(binary) ->
          {binary, Enum.any?(needles, &(is_atom(&1) and Atom.to_string(&1) == binary))}

        node, false ->
          {node, false}
      end)

    found
  end

  defp returns_nil?(ast, name) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        {:def, _, [{^name, _, _}, [do: nil]]} = node, _acc -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end
end
