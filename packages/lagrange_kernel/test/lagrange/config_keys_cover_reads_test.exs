defmodule Lagrange.ConfigKeysCoverReadsTest do
  @moduledoc "Every `LAGRANGE_*` variable a runtime package reads has an owning row (`platform/FR-228`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @packages Path.expand("../../..", __DIR__)
  @suite_and_tooling ~w(
    LAGRANGE_PATH LAGRANGE_DB_HOST LAGRANGE_DB_PORT LAGRANGE_INTEGRATION_CLI
    LAGRANGE_TEST_DB_USER LAGRANGE_TEST_DB_PASSWORD LAGRANGE_TEST_DB_HOST
    LAGRANGE_TEST_DB_PORT LAGRANGE_TEST_DB_NAME LAGRANGE_TEMPLATE_LOCK
  )

  @tag scenario: "platform/FR-228/S2"
  @tag subject: "platform/FR-228/S2/an-undeclared-read-is-named"
  test "a read no row declares is named with its file and line", %{tmp_dir: tmp} do
    file = Path.join(tmp, "new_thing.ex")

    File.write!(file, """
    defmodule NewThing do
      def value, do: System.get_env("LAGRANGE_NEW_THING")
      def known, do: Lagrange.Env.get("LAGRANGE_SANDBOX_TOOLCHAIN")
      def generated, do: quote(do: System.get_env("LAGRANGE_IN_GENERATED_CODE"))
    end
    """)

    assert undeclared([file], declared()) == [{"LAGRANGE_NEW_THING", file, 2}]
  end

  @tag subject: "platform/FR-228/S2/the-runtime-packages-read-only-declared-variables"
  test "the runtime packages read only variables an extension's config_keys declares" do
    misses = undeclared(runtime_sources(), declared())

    assert misses == [],
           Enum.map_join(misses, "\n", fn {variable, file, line} ->
             "#{Path.relative_to(file, @packages)}:#{line} reads #{variable}, which no extension's config_keys declares"
           end)
  end

  defp runtime_sources do
    for package <- runtime_packages(),
        file <- Path.wildcard(Path.join([@packages, package, "lib/**/*.ex"])),
        not String.contains?(file, "/lib/mix/"),
        do: file
  end

  defp runtime_packages do
    extensions =
      for mix <- Path.wildcard(Path.join(@packages, "*/mix.exs")),
          File.read!(mix) =~ "lagrange_extensions:",
          do: mix |> Path.dirname() |> Path.basename()

    ["lagrange_kernel" | extensions]
  end

  defp declared do
    for file <- Path.wildcard(Path.join(@packages, "*/lib/**/*.ex")),
        [_all, variable] <- Regex.scan(~r/variable: "([A-Z][A-Z0-9_]*)"/, File.read!(file)),
        into: MapSet.new(@suite_and_tooling),
        do: variable
  end

  defp undeclared(files, declared) do
    for file <- files,
        {variable, line} <- reads(file),
        variable not in declared,
        do: {variable, file, line}
  end

  defp reads(file) do
    {_ast, reads} =
      file
      |> File.read!()
      |> Code.string_to_quoted!(columns: false)
      |> Macro.prewalk([], fn
        {:quote, _meta, _body}, acc ->
          {nil, acc}

        {{:., _, [{:__aliases__, _, path}, fun]}, meta, ["LAGRANGE_" <> _ = variable | _]} = node,
        acc ->
          if reader?(List.last(path), fun),
            do: {node, [{variable, meta[:line]} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(reads)
  end

  defp reader?(:System, fun), do: fun in [:get_env, :fetch_env, :fetch_env!]
  defp reader?(:Env, fun), do: fun in [:get, :fetch, :fetch!]
  defp reader?(_module, _fun), do: false
end
