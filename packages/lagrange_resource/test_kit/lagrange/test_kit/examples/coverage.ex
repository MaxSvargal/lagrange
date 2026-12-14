if Mix.env() == :test do
  defmodule Lagrange.Examples.Coverage do
    @moduledoc """
    The declarations with outcomes that no loaded companion covers
    (`verification/FR-003`), and the declared outcomes no example covers.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info
    alias Lagrange.Resource.Verification

    @doc "The subject keys of `resources`' declared outcomes no companion in `companions` covers."
    @spec uncovered([module()], [module()]) :: [String.t()]
    def uncovered(resources, companions) do
      covered = MapSet.new(companions, &Info.subject/1)

      for resource <- resources,
          Verification.Info.verified?(resource),
          %{action: action} <- Verification.Info.outcomes(resource),
          {resource, action} not in covered do
        Info.key({resource, action})
      end
    end

    @doc """
    The declared outcomes of `resources` that no example of a loaded companion
    covers, as `{subject key, outcome}`: an outcome is covered by an example of
    the same action that expects it, written or derived. A skip key in `skipped`
    naming the action, `{resource, action}`, or the outcome,
    `{resource, action, {:outcome, outcome}}`, takes it out
    (`report-what-the-kit-could-not-check`).
    """
    @spec uncovered_outcomes([module()], [term()], [module()]) :: [{String.t(), term()}]
    def uncovered_outcomes(resources, skipped, companions \\ companions()) do
      covered = covered_outcomes(companions)
      skipped = MapSet.new(skipped)

      for resource <- resources,
          Verification.Info.verified?(resource),
          %{action: action, outcomes: outcomes} <- Verification.Info.outcomes(resource),
          not MapSet.member?(skipped, {resource, action}),
          outcome <- outcomes,
          not MapSet.member?(covered, {resource, action, outcome}),
          not MapSet.member?(skipped, {resource, action, {:outcome, outcome}}) do
        {Info.key({resource, action}), outcome}
      end
    end

    defp covered_outcomes(companions) do
      for companion <- companions,
          {resource, action} <- [Info.subject(companion)],
          meta <- Info.examples(companion),
          into: MapSet.new(),
          do: {resource, action, Map.get(meta, :outcome)}
    end

    @doc false
    @spec resources(atom()) :: [module()]
    def resources(app) do
      for domain <- Lagrange.Config.get_env(app, :ash_domains, []),
          resource <- Ash.Domain.Info.resources(domain),
          do: resource
    end

    @doc false
    @spec companions() :: [module()]
    def companions do
      for {module, _} <- :code.all_loaded(), Info.companion?(module), do: module
    end

    @doc """
    Requires each companion file, a `*_examples_test.exs` under `paths`, whose
    `use Lagrange.Examples, for:` names one of `resources`, so a suite's check
    finds it whether or not the run selected the file. Answers the files it required.
    """
    @spec require_companions([module()], [Path.t()]) :: [Path.t()]
    def require_companions(resources, paths \\ test_paths()) do
      for path <- paths,
          file <- Path.wildcard(Path.join(path, "**/*_examples_test.exs")),
          subject(file) in resources,
          Code.require_file(file),
          do: file
    end

    defp test_paths, do: (Mix.Project.get() && Mix.Project.config()[:test_paths]) || ["test"]

    defp subject(file) do
      case Code.string_to_quoted(File.read!(file)) do
        {:ok, ast} ->
          ast
          |> Macro.prewalk(nil, fn
            {:use, _, [{:__aliases__, _, [:Lagrange, :Examples]}, opts]} = node, nil ->
              {node, for_subject(opts)}

            node, found ->
              {node, found}
          end)
          |> elem(1)

        {:error, _} ->
          nil
      end
    end

    defp for_subject(opts) when is_list(opts) do
      case List.keyfind(opts, :for, 0) do
        {:for, {{:__aliases__, _, names}, _action}} ->
          if Enum.all?(names, &is_atom/1), do: Module.concat(names)

        _other ->
          nil
      end
    end

    defp for_subject(_opts), do: nil
  end
end
