defmodule Gatehouse.TierConsumersTest do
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

  @tag scenario: "platform/FR-092/S1"
  test "a product naming an untagged module gets the module and each file, and nothing changes",
       %{tmp_dir: dir} do
    framework =
      put(Path.join(dir, "packages/fw"), %{
        "api.snapshot" => "",
        "lib/fw/bare.ex" => "defmodule Fw.Bare do\n  @moduledoc \"Text only.\"\nend\n",
        "lib/fw/undocumented.ex" => "defmodule Fw.Undocumented do\nend\n",
        "lib/fw/open.ex" => """
        defmodule Fw.Open do
          @moduledoc tier: :public
          @moduledoc "Open."
        end
        """,
        "lib/fw/kit.ex" => "defmodule Fw.Kit do\n  @moduledoc tier: :extension\nend\n",
        "lib/fw/inner.ex" => "defmodule Fw.Inner do\n  @moduledoc tier: :internal\nend\n",
        "lib/fw/hidden.ex" => "defmodule Fw.Hidden do\n  @moduledoc false\nend\n"
      })

    root =
      put(Path.join(dir, "product"), %{
        "lib/a.ex" => """
        defmodule P.A do
          alias Fw.{Bare, Hidden, Inner, Kit, Open}
          def x, do: {Bare.x(), Hidden.x(), Inner.x(), Kit.x(), Open.x()}
        end
        """,
        "test/b_test.exs" => "defmodule P.B do\n  Fw.Bare.x()\n  Fw.Undocumented.x()\nend\n"
      })

    git(root, ~w(init -b main -q))
    git(root, ~w(add -A))
    before = System.cmd("git", ~w(status --porcelain), cd: root)

    assert Tier.consumers_report(root, [framework]) ==
             """
             Fw.Bare
               lib/a.ex
               test/b_test.exs
             Fw.Undocumented
               test/b_test.exs
             2 untagged framework modules named\
             """

    assert System.cmd("git", ~w(status --porcelain), cd: root) == before
  end
end
