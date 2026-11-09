defmodule LagrangeAdminKit.Platform.CheatSheetsTest do
  @moduledoc """
  `platform/FR-063/S1`: each package's DSL reference matches its declaration,
  for every package this kit loads; the `package_surface` step runs each
  package's `mix cheat_sheets --check`.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  defp packages do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        [_, list] <- [Regex.run(~r/spark\.cheat_sheets --extensions ([\w.,]+)/, File.read!(mix))],
        app = app(Path.dirname(mix)),
        Application.load(app) in [:ok, {:error, {:already_loaded, app}}],
        do: {Path.dirname(mix), Enum.map(String.split(list, ","), &Module.concat([&1]))}
  end

  defp app(dir) do
    [_, app] = Regex.run(~r/\bapp:\s*:(\w+)/, File.read!(Path.join(dir, "mix.exs")))
    String.to_atom(app)
  end

  defp extension?(module) do
    Code.ensure_loaded?(module) and
      Spark.Dsl.Extension in List.flatten(
        Keyword.get_values(module.module_info(:attributes), :behaviour)
      )
  end

  @tag scenario: "platform/FR-063/S1"
  test "every extension's reference is what its declaration writes, or the check names the command" do
    assert [_ | _] = packages()

    for {dir, listed} <- packages() do
      package = Path.basename(dir)
      fix = "run `mix cheat_sheets` in packages/#{package}"

      declared =
        for module <- Application.spec(app(dir), :modules) || [],
            extension?(module),
            String.starts_with?(to_string(module.module_info(:compile)[:source]), dir <> "/lib/"),
            do: module

      assert Enum.sort(declared) == Enum.sort(listed),
             "#{package}: its `cheat_sheets` alias lists #{inspect(listed)}, it declares #{inspect(declared)}"

      for extension <- listed do
        path =
          Path.join([
            dir,
            "documentation/dsls",
            "DSL-#{Spark.Mix.Helpers.extension_name(extension, [])}.md"
          ])

        assert File.read(path) == {:ok, Spark.CheatSheet.cheat_sheet(extension)},
               "#{inspect(extension)}: #{Path.relative_to(path, @root)} differs from its DSL; #{fix}"
      end
    end
  end
end
