defmodule Gatehouse.Fixture do
  @moduledoc "Writes a fixture project from `test/fixtures` under a fresh directory."

  @dir Path.expand("../fixtures", __DIR__)

  def write!(name, tag) do
    root = Path.join(System.tmp_dir!(), "gatehouse-#{tag}-#{System.unique_integer([:positive])}")
    {files, _} = Code.eval_file(Path.join(@dir, "#{name}.exs"))

    for {path, contents} <- files do
      full = Path.join(root, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, contents)
    end

    root
  end

  def ports, do: %{Shop.Engine.Store => Shop.Engine.Store.Fake}
end
