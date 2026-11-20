# protects: coding-loop/FR-654 setup proposes a product's loop: [prepare:] from its assets signs and leaves a written one alone
defmodule Lagrange.Loop.PrepareSignsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.PrepareSigns

  @alias_mix """
  defmodule P.MixProject do
    use Mix.Project

    def project, do: [app: :p, aliases: aliases()]

    defp aliases do
      [setup: ["deps.get"], "assets.build": ["tailwind p", "esbuild p"]]
    end
  end
  """

  @plain_mix """
  defmodule P.MixProject do
    use Mix.Project

    # mix assets.build is not defined here
    def project, do: [app: :p, aliases: ["assets.build.css": ["tailwind p"]]]
  end
  """

  defp project!(root, files) do
    for {path, body} <- files do
      file = Path.join(root, path)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, body)
    end

    root
  end

  @tag scenario: "coding-loop/FR-654/S1"
  test "a root project with assets is proposed assets.build", %{tmp_dir: dir} do
    gatehouse = "[extensions: [Lagrange.Loop.Config], loop: [gate: \"precommit\"]]\n"

    root =
      project!(Path.join(dir, "root"), %{
        "mix.exs" => @alias_mix,
        "assets/js/app.js" => "",
        ".gatehouse.exs" => gatehouse
      })

    assert PrepareSigns.proposal(root) == [["assets.build"]]
    assert PrepareSigns.line(root) =~ ~s(prepare: [["assets.build"]])
    assert File.read!(Path.join(root, ".gatehouse.exs")) == gatehouse
  end

  @tag scenario: "coding-loop/FR-654/S2"
  test "an umbrella app with assets is proposed its own assets.build", %{tmp_dir: dir} do
    root =
      project!(Path.join(dir, "umbrella"), %{
        "mix.exs" => "defmodule U.MixProject do\n  use Mix.Project\nend\n",
        "apps/web/mix.exs" => @alias_mix,
        "apps/web/assets/js/app.js" => "",
        "apps/core/mix.exs" => @plain_mix
      })

    assert PrepareSigns.proposal(root) == [["cmd", "--app", "web", "mix", "assets.build"]]
  end

  @tag scenario: "coding-loop/FR-654/S3"
  test "no alias, or a written prepare:, proposes nothing", %{tmp_dir: dir} do
    bare = project!(Path.join(dir, "bare"), %{"mix.exs" => @plain_mix, "assets/app.js" => ""})

    written =
      project!(Path.join(dir, "written"), %{
        "mix.exs" => @alias_mix,
        "assets/app.js" => "",
        ".gatehouse.exs" => "[extensions: [Lagrange.Loop.Config], loop: [prepare: []]]\n"
      })

    assert PrepareSigns.proposal(bare) == nil
    assert PrepareSigns.line(bare) == nil
    assert PrepareSigns.proposal(written) == nil
  end
end
