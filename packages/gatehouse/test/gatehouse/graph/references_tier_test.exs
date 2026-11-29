defmodule Gatehouse.Graph.ReferencesTierTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tier

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, files) do
    for {rel, body} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    dir
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  @tag scenario: "platform/FR-088/S1"
  test "a product naming a module with a text moduledoc and no tag counts one internal reference",
       %{tmp_dir: dir} do
    framework =
      put(Path.join(dir, "packages/fw"), %{
        "api.snapshot" => "",
        "lib/fw/bare.ex" => "defmodule Fw.Bare do\n  @moduledoc \"Text only.\"\nend\n",
        "lib/fw/open.ex" => """
        defmodule Fw.Open do
          @moduledoc "Open."
          @moduledoc tier: :public
        end
        """,
        "lib/fw/kit.ex" => "defmodule Fw.Kit do\n  @moduledoc tier: :extension\nend\n"
      })

    root =
      put(Path.join(dir, "product"), %{
        "lib/a.ex" => """
        defmodule P.A do
          alias Fw.{Bare, Kit, Open}
          def x, do: {Bare.x(), Kit.x(), Open.x()}
        end
        """
      })

    git(root, ~w(init -b main -q))
    assert Tier.references(root, Tier.framework([framework])) == [{Fw.Bare, "lib/a.ex"}]
  end
end
