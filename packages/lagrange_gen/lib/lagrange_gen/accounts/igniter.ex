if Code.ensure_loaded?(Igniter) do
  defmodule LagrangeGen.Accounts.Igniter do
    @moduledoc "Applies `LagrangeGen.Accounts` to an existing application's files."

    # A function, not an attribute: calling `LagrangeGen.Plan` at compile time
    # made this module compile-connected to it (`platform/FR-064`).
    defp files do
      [
        "mix.exs",
        ".formatter.exs",
        LagrangeGen.Plan.path(),
        LagrangeGen.Plan.old_path(),
        "AGENTS.md",
        "test/test_helper.exs",
        "test/pages_test.exs"
      ]
    end

    @globs [
      "config/*.exs",
      "lib/**/*.{ex,heex}",
      "priv/repo/seeds/*.exs",
      "test/*_web/operations/*_test.exs"
    ]

    @doc """
    `igniter`, wired for its plan with `items` added and then by `extra`,
    another item's `wire(files, app, plan)`. With `extra` the migrations are
    left to `mix ash.codegen`, run once its dependencies are fetched.
    """
    def wire(igniter, items, extra \\ nil) do
      igniter
      |> rewrite(fn files, app ->
        plan = plan(files)
        plan = %{plan | items: Enum.uniq(plan.items ++ items)}

        files
        |> LagrangeGen.Accounts.wire(app, plan)
        |> then(&if(extra, do: extra.(&1, app, plan), else: &1))
      end)
      |> stale(fn files ->
        plan = plan(files)
        %{plan | items: Enum.uniq(plan.items ++ items)}
      end)
      |> then(fn igniter ->
        if extra,
          do:
            Igniter.add_notice(
              igniter,
              "Run `mix deps.get` and `mix ash.codegen #{List.last(items)}` to add its tables."
            ),
          else: LagrangeGen.codegen(igniter, List.last(items))
      end)
    end

    @doc "The plan among `files` (`path => contents`), or an empty one."
    def plan(files) do
      case files[LagrangeGen.Plan.path()] || files[LagrangeGen.Plan.old_path()] do
        nil -> LagrangeGen.Plan.new(%{})
        json -> LagrangeGen.Plan.decode!(json)
      end
    end

    @doc """
    `igniter` wired again for `plan`, the plan `lagrange_gen.gen.plan`
    applies (`platform/FR-225`): an unedited claim and role matrix follow
    it, and each edited one is kept and named in a notice.
    """
    def rewire(igniter, %LagrangeGen.Plan{} = plan) do
      igniter
      |> rewrite(fn files, app -> LagrangeGen.Accounts.wire(files, app, plan) end)
      |> stale(fn _files -> plan end)
    end

    # A notice for each file a person edited that the plan would rewrite
    # (`platform/FR-224`): the wiring keeps it, so say what the plan wants.
    defp stale(igniter, plan_of) do
      {igniter, files} = included(igniter)
      app = to_string(LagrangeGen.app(igniter))

      files
      |> then(&LagrangeGen.Accounts.stale(&1, app, plan_of.(&1)))
      |> Enum.reduce(igniter, fn {path, wanted}, igniter ->
        Igniter.add_notice(igniter, "#{path} was edited, so it was kept as it is; #{wanted}.")
      end)
    end

    defp included(igniter) do
      igniter =
        Enum.reduce(files(), igniter, &Igniter.include_existing_file(&2, &1))
        |> then(fn igniter -> Enum.reduce(@globs, igniter, &Igniter.include_glob(&2, &1)) end)

      files =
        for source <- Rewrite.sources(igniter.rewrite),
            into: %{},
            do: {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}

      {igniter, files}
    end

    @doc "`igniter` with `fun`, given its files (`path => contents`) and the app's name, applied to them."
    def rewrite(igniter, fun) do
      app = to_string(LagrangeGen.app(igniter))
      {igniter, files} = included(igniter)

      files
      |> fun.(app)
      |> Enum.reduce(igniter, fn {path, content}, igniter ->
        case Map.fetch(files, path) do
          {:ok, ^content} ->
            igniter

          {:ok, _before} ->
            Igniter.update_file(igniter, path, &Rewrite.Source.update(&1, :content, content))

          :error ->
            Igniter.create_new_file(igniter, path, content, on_exists: :skip)
        end
      end)
    end
  end
end
