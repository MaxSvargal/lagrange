defmodule Gatehouse.TierSurfaceTest do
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

  @tag scenario: "platform/FR-088/S2"
  test "the surface lists each public and extension module by package, and no other",
       %{tmp_dir: dir} do
    fw =
      put(Path.join(dir, "packages/fw"), %{
        "lib/fw/bare.ex" => "defmodule Fw.Bare do\n  @moduledoc \"Text only.\"\nend\n",
        "lib/fw/undocumented.ex" => "defmodule Fw.Undocumented do\nend\n",
        "lib/fw/open.ex" => """
        defmodule Fw.Open do
          @moduledoc "Open."
          @moduledoc tier: :public
        end
        """,
        "lib/fw/kit.ex" => "defmodule Fw.Kit do\n  @moduledoc tier: :extension\nend\n",
        "lib/fw/inner.ex" => "defmodule Fw.Inner do\n  @moduledoc tier: :internal\nend\n",
        "lib/fw/hidden.ex" => "defmodule Fw.Hidden do\n  @moduledoc false\nend\n"
      })

    kit =
      put(Path.join(dir, "packages/kit"), %{
        "lib/kit.ex" => """
        defmodule Kit do
          @moduledoc "Kit."
          @moduledoc tier: :public
        end
        """
      })

    assert Tier.surface_report([fw, kit]) ==
             """
             fw
               Fw.Kit  extension
               Fw.Open  public
             kit
               Kit  public\
             """
  end
end
