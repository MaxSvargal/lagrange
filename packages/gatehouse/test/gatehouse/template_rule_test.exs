defmodule Gatehouse.TemplateRuleTest do
  @moduledoc "`platform/FR-098`: a heredoc holding a module fails the gate at its file and line."
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Templates

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir) do
    [%{name: "module_heredoc", check: check}] = Templates.rules(lib: "packages/*/lib/**/*.ex")
    check.(dir)
  end

  @tag scenario: "platform/FR-098/S1"

  @tag subject: "platform/FR-098/S1/a-heredoc-opening-a-module-is-named-by"
  test "a heredoc opening a module is named by file and line", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/gen.ex", ~S'''
    defmodule Pkg.Gen do
      def source do
        """
        defmodule MyApp.Thing do
        end
        """
      end
    end
    ''')

    put(dir, "packages/pkg/lib/sigil.ex", ~S"""
    defmodule Pkg.Sigil do
      def source, do: ~S'''
      defmodule MyAppWeb.Thing do
      end
      '''
    end
    """)

    assert [
             %{file: "packages/pkg/lib/gen.ex", line: 3},
             %{file: "packages/pkg/lib/sigil.ex", line: 2}
           ] = findings(dir) |> Enum.sort_by(& &1.file)
  end

  @tag scenario: "platform/FR-098/S1"

  @tag subject: "platform/FR-098/S1/prose-naming-a-module-a-template-file"
  test "prose naming a module, a template file and a spelled name pass", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/doc.ex", ~S'''
    defmodule Pkg.Doc do
      @moduledoc """
      Implement it:

          defmodule MyApp.Thing do
          end
      """

      def needle(app), do: spell("defmodule MyAppWeb.OwnerHTML do", app)
    end
    ''')

    put(dir, "packages/pkg/priv/templates/thing.ex", "defmodule MyApp.Thing do\nend\n")

    assert findings(dir) == []
  end
end
