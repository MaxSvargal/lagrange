# protects: a module's `facade:` read the same whether written as an alias or as a string
defmodule Gatehouse.Graph.ReferencesFacadeTest do
  use ExUnit.Case, async: true
  # guards: the `facade:` reader of Gatehouse.Graph.References

  alias Gatehouse.Graph.References

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a facade written as a string names the same module as one written as an alias",
       %{tmp_dir: dir} do
    path = Path.join(dir, "plugs.ex")

    File.write!(path, """
    defmodule Fw.Plug.Aliased do
      @moduledoc tier: :internal, facade: Fw.Router
    end

    defmodule Fw.Plug.Named do
      @moduledoc tier: :internal, facade: "Fw.Router"
    end
    """)

    assert References.facades(path) == %{Fw.Plug.Aliased => Fw.Router, Fw.Plug.Named => Fw.Router}
  end
end
