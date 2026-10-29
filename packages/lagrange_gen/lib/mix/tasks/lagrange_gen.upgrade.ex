if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Upgrade do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.upgrade 0.1.0 1.0.0"
    @moduledoc """
    Upgrades an application from one SDK version to another
    (`platform/FR-015`). From `axonn_kit` 0.1 to 1.0 it renames every
    `AxonnKit` reference to its `LagrangeApp` or `LagrangeGen` module, replaces the
    `axonn_kit` dependency with `LagrangeGen.dependencies/0` and removes
    `vendor/axonn_kit`. An application with none of these is left as it is.
    From 1.0 to 1.1 it puts the tests on `lagrange_test_kit` (`to_test_kit/2`).
    From 1.1 to 1.2 it puts the generated client address and scope helpers on
    `lagrange_app` (`to_runtime_helpers/2`). From 1.2 to 1.3 the dev endpoint
    keeps the last good build and shows no debug page (`to_last_good_build/2`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades an application to a newer lagrange_gen"

    use Igniter.Mix.Task

    @kit Module.concat(["AxonnKit"])
    @to_app [
      {Module.concat(["AxonnKit.Extensions.Migration"]), LagrangeApp.Extensions.Migration},
      {Module.concat(["AxonnKit.Probe.Form"]), LagrangeApp.Probe.Form},
      {Module.concat(["AxonnKit.Probe"]), LagrangeApp.Probe},
      {Module.concat(["AxonnKit.Wiring"]), LagrangeApp.Wiring},
      {Module.concat(["AxonnKit.Naming"]), LagrangeApp.Naming}
    ]

    @vendor "vendor/axonn_kit"

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example, positional: [:from, :to]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      %{from: from, to: to} = igniter.args.positional
      Igniter.Upgrades.run(igniter, from, to, upgrades(), [])
    end

    @doc "The upgrade steps, by the version they lead to."
    def upgrades,
      do: %{
        "1.0.0" => [&from_kit/2],
        "1.1.0" => [&to_test_kit/2],
        "1.2.0" => [&to_runtime_helpers/2],
        "1.3.0" => [&to_last_good_build/2]
      }

    @bare_reloader ~r/^([ \t]*)plug Phoenix\.CodeReloader[ \t]*$/m
    @debug_errors ~r/^([ \t]*)debug_errors: true\b/m

    @doc """
    Keeps the last good build serving in the dev endpoint (`studio/FR-419`):
    a bare `plug Phoenix.CodeReloader` gets `LagrangeApp.LastGoodBuild.reload/2`
    as its reloader, and `debug_errors: true` in `config/dev.exs` becomes
    `false`. An edited line is left as it is.
    """
    def to_last_good_build(igniter, _opts) do
      igniter
      |> edit_source(
        LagrangeGen.web_dir(igniter) <> "/endpoint.ex",
        fn content ->
          Regex.replace(
            @bare_reloader,
            content,
            "\\1plug Phoenix.CodeReloader, reloader: &LagrangeApp.LastGoodBuild.reload/2"
          )
        end,
        format?: false
      )
      |> edit_source(
        "config/dev.exs",
        &Regex.replace(@debug_errors, &1, "\\1debug_errors: false"),
        format?: false
      )
    end

    @who [
      as: [
        ~S"defp as(nil, _read), do: [] defp as(scope, read), do: records(&read.(&1 ++ scope))",
        ~S"defp as(nil, _read, _filter), do: [] defp as(scope, read, filter), do: records(&read.(&1 ++ scope), filter)",
        ~S"defp as(nil, _read, _filter, _list), do: [] defp as(scope, read, filter, list), do: records(&read.(&1 ++ scope), filter, list)"
      ],
      person: [~S"defp person(%{user: %{} = user}), do: [actor: user] defp person(_who), do: nil"],
      member: [
        ~S"defp member(%{user: %{} = user, organization_id: organization}) when is_binary(organization), do: [actor: user, tenant: organization] defp member(_who), do: nil"
      ],
      user_id: [~S"defp user_id(%{user: %{id: id}}), do: id defp user_id(_who), do: nil"]
    ]

    @doc """
    Puts the generated runtime helpers on `lagrange_app` (`design/FR-336`): a
    generated `ClientAddress` becomes one call to `LagrangeApp.RemoteIp`, and
    the generated `as`, `person`, `member` and `user_id` of page data,
    record pages and operations become an `LagrangeApp.Who` import, each `as`
    call passing its read to `records`. A file or helper edited since it was
    generated is left as it is.
    """
    def to_runtime_helpers(igniter, _opts) do
      dir = LagrangeGen.web_dir(igniter)

      igniter
      |> client_address(dir <> "/client_address.ex")
      |> who(dir <> "/page_data.ex")
      |> who(dir <> "/records.ex")
      |> who(dir <> "/operations.ex")
    end

    defp client_address(igniter, path) do
      app = LagrangeGen.app(igniter)
      web = inspect(LagrangeGen.web(igniter))

      edit_source(igniter, path, fn content ->
        if LagrangeGen.Accounts.generated_client_address?(content, web, to_string(app)),
          do:
            LagrangeGen.Accounts.spell(
              LagrangeGen.Accounts.Sources.client_address(),
              to_string(app)
            ),
          else: content
      end)
    end

    defp who(igniter, path) do
      edit_source(igniter, path, fn content ->
        {content, names} =
          for {name, sources} <- @who, source <- sources, reduce: {content, []} do
            {content, names} ->
              pattern = helper_pattern(source)

              if content =~ pattern,
                do: {String.replace(content, pattern, ""), [name | names]},
                else: {content, names}
          end

        case names |> Enum.uniq() |> Enum.reverse() do
          [] -> content
          names -> content |> as_calls(:as in names) |> import_who(names)
        end
      end)
    end

    defp helper_pattern(source) do
      body =
        source
        |> String.split(~r/\s+/)
        |> Enum.map_join("\\s+", &Regex.escape/1)

      Regex.compile!("\\n(?:[ \\t]*\\n)?[ \\t]*" <> body <> "[ \\t]*(?=\\n)")
    end

    defp as_calls(content, false), do: content

    defp as_calls(content, true) do
      Regex.replace(
        ~r/\bas\(\s*((?:person|member)\(who\)),\s*(fn opts ->.*?end)/s,
        content,
        "records(as(\\1, \\2)"
      )
    end

    defp import_who(content, names) do
      arities = [as: 2, person: 1, member: 1, user_id: 1]
      only = Enum.map_join(names, ", ", &"#{&1}: #{arities[&1]}")
      line = "\n  import LagrangeApp.Who, only: [#{only}]\n"
      moduledoc = ~r/^  @moduledoc (?:"""\n.*?\n  """|"(?:[^"\\]|\\.)*")\n/ms

      if content =~ moduledoc,
        do: Regex.replace(moduledoc, content, &(&1 <> line), global: false),
        else: Regex.replace(~r/^defmodule .* do\n/m, content, &(&1 <> line), global: false)
    end

    defp edit_source(igniter, path, edit, opts \\ []) do
      if Igniter.exists?(igniter, path) do
        Igniter.update_file(
          igniter,
          path,
          fn source ->
            content = Rewrite.Source.get(source, :content)
            edited = edit.(content)

            if edited == content,
              do: source,
              else: Rewrite.Source.update(source, :content, edited)
          end,
          opts
        )
      else
        igniter
      end
    end

    @doc """
    Puts the tests on `lagrange_test_kit` (`testing/FR-058`): its case templates
    under `test/support`, compiled in test, the kit dependency, its config
    line and `LagrangeTestKit.start/1` in the helper. No `*_test.exs` changes.
    """
    def to_test_kit(igniter, _opts) do
      app = LagrangeGen.app(igniter)

      repo =
        if Igniter.exists?(igniter, "lib/#{app}/repo.ex"), do: inspect(LagrangeGen.repo(igniter))

      web = inspect(LagrangeGen.web(igniter))
      with_repo = if repo, do: ", repo: #{repo}", else: ""

      start =
        if repo,
          do: "LagrangeTestKit.start(repos: [#{repo}], sandbox: :manual)",
          else: "LagrangeTestKit.start()"

      igniter
      |> Igniter.create_new_file(
        "test/support/data_case.ex",
        "defmodule #{inspect(LagrangeGen.prefix(igniter))}.DataCase do\n  use LagrangeTestKit.DataCase#{with_repo}\nend\n",
        on_exists: :skip
      )
      |> Igniter.create_new_file(
        "test/support/conn_case.ex",
        "defmodule #{web}.ConnCase do\n  use LagrangeTestKit.ConnCase, endpoint: #{web}.Endpoint#{with_repo}\nend\n",
        on_exists: :skip
      )
      |> edit_text(
        "test/test_helper.exs",
        "LagrangeTestKit.start(",
        &String.replace(&1, "ExUnit.start()", start)
      )
      |> edit_text(
        "config/test.exs",
        "test_kit: true",
        &(String.trim_trailing(&1) <> "\n\nconfig :lagrange_app, test_kit: true\n")
      )
      |> edit_text("mix.exs", "elixirc_paths", &compile_support/1)
      |> add_dependencies()
    end

    defp edit_text(igniter, path, present, edit) do
      if Igniter.exists?(igniter, path) do
        Igniter.update_file(igniter, path, fn source ->
          content = Rewrite.Source.get(source, :content)

          if content =~ present,
            do: source,
            else: Rewrite.Source.update(source, :content, edit.(content))
        end)
      else
        igniter
      end
    end

    defp compile_support(content) do
      content
      |> String.replace(
        ~r/^(\s*)deps: deps\(\)/m,
        "\\1elixirc_paths: elixirc_paths(Mix.env()),\n\\1deps: deps()",
        global: false
      )
      |> String.replace(
        ~r/^(\s*)defp deps do/m,
        "\\1defp elixirc_paths(:test), do: [\"lib\", \"test/support\"]\n\\1defp elixirc_paths(_env), do: [\"lib\"]\n\n\\1defp deps do",
        global: false
      )
    end

    defp add_dependencies(igniter) do
      missing =
        Enum.filter(LagrangeGen.dependencies(), fn dep ->
          name = dep |> Code.eval_string() |> elem(0) |> elem(0)
          Igniter.Project.Deps.get_dep(igniter, name) == {:ok, nil}
        end)

      if missing == [],
        do: igniter,
        else: Igniter.update_elixir_file(igniter, "mix.exs", &append_dependencies(&1, missing))
    end

    @doc false
    def from_kit(igniter, _opts) do
      igniter
      |> rename(@to_app ++ [{@kit, LagrangeGen}])
      |> swap_dependency()
      |> remove_vendored()
    end

    defp rename(igniter, pairs) do
      Enum.reduce(pairs, igniter, fn {old, new}, acc ->
        Igniter.Refactors.Rename.rename_module(acc, old, new)
      end)
    end

    defp swap_dependency(igniter) do
      case Igniter.Project.Deps.get_dep(igniter, :axonn_kit) do
        {:ok, entry} when is_binary(entry) ->
          igniter
          |> Igniter.Project.Deps.remove_dep(:axonn_kit)
          |> add_dependencies()

        _absent ->
          igniter
      end
    end

    defp append_dependencies(zipper, sources) do
      with {:ok, zipper} <- Igniter.Code.Module.move_to_module_using(zipper, Mix.Project),
           {:ok, zipper} <- Igniter.Code.Function.move_to_defp(zipper, :deps, 0),
           zipper = Sourceror.Zipper.rightmost(zipper),
           true <- Igniter.Code.List.list?(zipper) do
        Enum.reduce(sources, {:ok, zipper}, fn source, {:ok, zipper} ->
          Igniter.Code.List.append_to_list(zipper, Sourceror.parse_string!(source))
        end)
      else
        _ ->
          {:warning,
           "deps/0 in mix.exs does not end in a list; add #{Enum.join(sources, " and ")} to it by hand."}
      end
    end

    defp remove_vendored(igniter) do
      @vendor
      |> Path.join("**/*")
      |> Path.wildcard(match_dot: true)
      |> Enum.filter(&File.regular?/1)
      |> Enum.reduce(igniter, &Igniter.rm(&2, &1))
    end
  end
end
