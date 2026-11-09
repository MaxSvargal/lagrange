defmodule Gatehouse.OpenSpec.SchemasTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Schemas

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "openspec"))
    %{root: root, path: Path.join(root, "openspec/schemas")}
  end

  test "an absent link is made to the package's schemas", %{root: root, path: path} do
    assert Schemas.link(root) == :ok
    assert File.read_link!(path) == Schemas.dir()
    assert File.dir?(Path.join(path, "lagrange"))
  end

  test "a link to another checkout is replaced", %{root: root, path: path} do
    File.ln_s!(Path.join(root, "elsewhere"), path)

    assert Schemas.link(root) == :ok
    assert File.read_link!(path) == Schemas.dir()
  end

  test "a relative link resolving to the package's schemas is left alone", %{
    root: root,
    path: path
  } do
    relative = Path.relative_to(Schemas.dir(), Path.join(root, "openspec"), force: true)
    File.ln_s!(relative, path)

    assert Schemas.link(root) == :unchanged
    assert File.read_link!(path) == relative
  end

  describe "a product schema stays" do
    @tag scenario: "verification/FR-1000/S1"
    test "the shipped schemas are linked beside it and it is unchanged", %{
      root: root,
      path: path
    } do
      File.mkdir_p!(Path.join(path, "product"))
      File.write!(Path.join(path, "product/schema.yaml"), "name: product\n")

      assert Schemas.link(root) == :ok
      assert File.read!(Path.join(path, "product/schema.yaml")) == "name: product\n"
      assert {:error, :einval} = File.read_link(path)

      assert "lagrange-minimal" in File.ls!(Schemas.dir())

      for name <- File.ls!(Schemas.dir()), name != "product" do
        assert File.read_link!(Path.join(path, name)) == Path.join(Schemas.dir(), name)
      end

      assert File.regular?(Path.join(path, "lagrange/schema.yaml"))
      assert Schemas.link(root) == :unchanged
    end

    @tag scenario: "verification/FR-1000/S1"
    test "a schema the product holds under a shipped name is left alone", %{
      root: root,
      path: path
    } do
      File.mkdir_p!(Path.join(path, "lagrange"))

      assert Schemas.link(root) == :ok
      assert {:error, :einval} = File.read_link(Path.join(path, "lagrange"))
      assert File.ls!(Path.join(path, "lagrange")) == []
      assert File.read_link!(Path.join(path, "lagrange-minimal")) =~ "lagrange-minimal"
    end

    @tag scenario: "verification/FR-1000/S1"
    test "a dangling link under a shipped name is pointed at the package", %{
      root: root,
      path: path
    } do
      File.mkdir_p!(path)
      File.ln_s!(Path.join(root, "gone/lagrange"), Path.join(path, "lagrange"))

      assert Schemas.link(root) == :ok
      assert File.read_link!(Path.join(path, "lagrange")) == Path.join(Schemas.dir(), "lagrange")
    end
  end

  test "a regular file is refused and named as one", %{root: root, path: path} do
    File.write!(path, "")

    assert {:error, reason} = Schemas.link(root)
    assert reason =~ "is a file, not a link"
    assert File.regular?(path)
  end

  test "the schemas directory is the resolved package's, read at run time" do
    assert Schemas.dir() == Path.join(File.cwd!(), "priv/openspec/schemas")
  end

  test "a repository with no openspec tree gets no link", %{tmp_dir: root} do
    bare = Path.join(root, "bare")
    File.mkdir_p!(bare)

    assert Schemas.link(bare) == :unchanged
    refute File.exists?(Path.join(bare, "openspec"))
  end
end
