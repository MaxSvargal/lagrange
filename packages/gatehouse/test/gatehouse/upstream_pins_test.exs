defmodule Gatehouse.UpstreamPinsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.UpstreamPins

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @sha_new "0d155f54cae9d04abdcf23f96aba84298668d71d"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp product(dir, dep_lines) do
    put(dir, ".gatehouse.exs", """
    [extensions: [Gatehouse.OpenSpec], openspec: [upstream: ["up"]]]
    """)

    put(dir, "up/packages/hosting/mix.exs", """
    defmodule Hosting.MixProject do
      use Mix.Project
      def project, do: [app: :hosting, description: "hosting", deps: deps()]

      defp deps do
        [
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.2", override: true},
          {:jason, "~> 1.4"}
        ]
      end
    end
    """)

    put(dir, "mix.exs", """
    defmodule Product.MixProject do
      use Mix.Project
      def project, do: [app: :product, deps: deps()]

      defp deps do
        [
    #{dep_lines}
        ]
      end
    end
    """)

    put(dir, "mix.lock", """
    %{
      "ex_sandbox": {:git, "/srv/git/ex_sandbox.git", "#{@sha_new}", [tag: "v1.12.3"]},
      "jason": {:hex, :jason, "1.4.4", "abc", [:mix], [], "hexpm", "def"},
    }
    """)
  end

  @tag scenario: "testing/FR-1194/S1"
  test "an override the upstream's packages do not declare fails without a reason",
       %{tmp_dir: dir} do
    product(dir, """
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true},
          {:jason, "~> 1.4", override: true}
    """)

    assert [sandbox, jason] = UpstreamPins.findings(dir)
    assert sandbox.file == "mix.exs"
    assert sandbox.line == 7
    refute sandbox.advisory

    assert sandbox.message =~
             "ex_sandbox is overridden to tag v1.12.3 (0d155f54cae9) and packages/hosting/mix.exs declares tag v1.12.2"

    assert jason.advisory
    assert jason.message =~ "the override can go"
  end

  @tag scenario: "testing/FR-1194/S2"
  test "a comment above the override names its reason and passes", %{tmp_dir: dir} do
    product(dir, """
          # Ahead of the upstream's pin until it moves to it.
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    assert UpstreamPins.findings(dir) == []
  end

  test "a trailing comment on the override's line names its reason", %{tmp_dir: dir} do
    product(dir, """
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true} # ahead
    """)

    assert UpstreamPins.findings(dir) == []
  end

  test "a comment that belongs to another dependency or sits further up names no reason",
       %{tmp_dir: dir} do
    product(dir, """
          {:jason, "~> 1.4"}, # the encoder
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    assert [%{line: 8, advisory: false}] = UpstreamPins.findings(dir)

    product(dir, """
          # Ahead of the upstream's pin until it moves to it.

          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    assert [%{line: 9, advisory: false}] = UpstreamPins.findings(dir)
  end

  test "the line is the override's own, not the first that names the dependency",
       %{tmp_dir: dir} do
    product(dir, """
          {:jason, "~> 1.4"},
          {:ex_sandbox,
           github: "FoundryStack/ex_sandbox",
           tag: "v1.12.3",
           override: true}
    """)

    assert [%{line: 8}] = UpstreamPins.findings(dir)
  end

  test "an upstream git declaration with no tag, ref or branch matches no override",
       %{tmp_dir: dir} do
    product(dir, """
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    put(dir, "up/packages/hosting/mix.exs", """
    defmodule Hosting.MixProject do
      use Mix.Project
      def project, do: [app: :hosting, deps: [{:ex_sandbox, github: "FoundryStack/ex_sandbox"}]]
    end
    """)

    assert [%{advisory: false} = finding] = UpstreamPins.findings(dir)
    assert finding.message =~ "declares the default branch"
  end

  test "a file that does not parse is a finding naming it", %{tmp_dir: dir} do
    product(dir, """
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    put(dir, "up/packages/hosting/mix.exs", "defmodule Broken do\n")

    assert [%{file: "packages/hosting/mix.exs"} = broken | _] = UpstreamPins.findings(dir)
    refute broken.advisory
    assert broken.message =~ "does not parse"
  end

  test "a project with no upstream has nothing to follow", %{tmp_dir: dir} do
    product(dir, """
          {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.12.3", override: true}
    """)

    put(dir, ".gatehouse.exs", "[]\n")
    assert UpstreamPins.findings(dir) == []
  end
end
