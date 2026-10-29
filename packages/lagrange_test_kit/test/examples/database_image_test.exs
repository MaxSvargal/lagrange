defmodule KitTest.Examples.DatabaseImageTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "deep/er"))
    :ok
  end

  @tag subject: "LagrangeTestKit.Database.image/reads-the-pin"
  test "the image is the nearest services.env's, found above the working directory", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "services.env"), "# pin\nAXONN_POSTGRES_IMAGE=pg:1@sha256:abc\n")

    assert Database.image(%{}, Path.join(dir, "deep/er")) == "pg:1@sha256:abc"
  end

  test "the variable beats the file", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "services.env"), "AXONN_POSTGRES_IMAGE=pg:1\n")

    assert Database.image(%{"AXONN_POSTGRES_IMAGE" => "pg:2"}, dir) == "pg:2"
  end

  @tag subject: "LagrangeTestKit.Database.image/names-both-sources"
  test "with neither, it raises naming the variable and the file" do
    error = assert_raise RuntimeError, fn -> Database.image(%{}, "/") end

    assert error.message =~ "AXONN_POSTGRES_IMAGE"
    assert error.message =~ "services.env"
  end

  test "a services.env without the key raises too", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "services.env"), "AXONN_CADDY_IMAGE=caddy:2\n")

    assert_raise RuntimeError, ~r/AXONN_POSTGRES_IMAGE/, fn -> Database.image(%{}, dir) end
  end
end
