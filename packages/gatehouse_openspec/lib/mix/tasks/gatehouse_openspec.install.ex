if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.GatehouseOpenspec.Install do
    use Boundary, classify_to: Gatehouse.OpenSpec
    @example "mix igniter.install gatehouse_openspec"
    @moduledoc """
    Adds the OpenSpec process to a project with an `openspec/` tree: the gates of `mix gatehouse.install`, the
    `openspec:` section with a `design_bytes:` limit, an `openspec` step on `prepush`, the `openspec.check`
    alias and the schema link on `mix setup`. Without a tree it changes nothing.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs the OpenSpec checks into a project with an openspec tree"

    use Igniter.Mix.Task

    alias Igniter.Code.{Keyword, List}

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :gatehouse,
        example: @example,
        only: [:dev, :test],
        dep_opts: [runtime: false],
        composes: ["gatehouse.install"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      if Igniter.exists?(igniter, "openspec") do
        igniter
        |> Igniter.compose_task("gatehouse.install", [])
        |> Igniter.update_elixir_file(".gatehouse.exs", &configure/1)
        |> Igniter.Project.TaskAliases.add_alias(:"openspec.check", [
          "gatehouse.openspec.check"
        ])
        |> Igniter.Project.MixProject.update(:cli, [:preferred_envs, :"openspec.check"], fn
          nil -> {:ok, {:code, :test}}
          zipper -> {:ok, zipper}
        end)
        |> Igniter.Project.TaskAliases.add_alias(:setup, "gatehouse.openspec.schemas",
          if_exists: :append
        )
        |> Igniter.create_or_update_file(".gitignore", "/openspec/schemas\n", &ignore_schemas/1)
      else
        Igniter.add_notice(igniter, "No openspec/ tree here, so nothing was installed.")
      end
    end

    defp configure(zipper) do
      with {:ok, zipper} <-
             Keyword.put_in_keyword(zipper, [:extensions], [Gatehouse.OpenSpec], fn list ->
               List.append_new_to_list(list, Gatehouse.OpenSpec)
             end),
           {:ok, zipper} <-
             Keyword.put_in_keyword(
               zipper,
               [:openspec],
               [root: "openspec", trees: ["."]],
               &{:ok, &1}
             ),
           {:ok, zipper} <-
             Keyword.put_in_keyword(
               zipper,
               [:openspec, :design_bytes],
               Sourceror.parse_string!("49_152"),
               &{:ok, &1}
             ) do
        prepush_step(zipper)
      end
    end

    defp prepush_step(zipper) do
      if Keyword.keyword_has_path?(zipper, [:gates, :prepush]) do
        Keyword.put_in_keyword(zipper, [:gates, :prepush], [], fn list ->
          if Sourceror.to_string(list.node) =~ "Gatehouse.OpenSpec",
            do: {:ok, list},
            else:
              List.append_to_list(
                list,
                Sourceror.parse_string!("{:openspec, Gatehouse.OpenSpec}")
              )
        end)
      else
        {:ok, zipper}
      end
    end

    defp ignore_schemas(source) do
      content = Rewrite.Source.get(source, :content)

      if "/openspec/schemas" in String.split(content, "\n"),
        do: source,
        else:
          Rewrite.Source.update(
            source,
            :content,
            String.trim_trailing(content) <> "\n/openspec/schemas\n"
          )
    end
  end
end
