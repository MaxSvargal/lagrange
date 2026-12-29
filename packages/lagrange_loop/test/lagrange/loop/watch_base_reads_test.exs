# protects: coding-loop/FR-417 one reading of the base opens each file of the view once, and a restarted watch parses only what changed
defmodule Lagrange.Loop.WatchBaseReadsTest do
  use Lagrange.Loop.Case, async: true

  setup %{dir: dir} do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_YAML_CACHE" => Path.join(dir, "yaml-cache")})
    :ok
  end

  # Eight changes, each depending on the ones before it.
  defp chain!(dir) do
    names = for i <- 1..8, do: "c#{i}"

    changes =
      for {name, i} <- Enum.with_index(names), into: %{} do
        meta = "status: approved\ndepends_on: [#{names |> Enum.take(i) |> Enum.join(", ")}]\n"
        contract = contract_of([{"Fixture.#{String.upcase(name)}", "read"}], ["app_#{name}"])
        {name, planned(meta, %{contract: contract})}
      end

    repo!(dir, changes)
  end

  defp reads(fun) do
    test = self()
    ref = make_ref()

    Gatehouse.Config.put_scoped(:file_reader, fn path ->
      send(test, {ref, path})
      :file.read_file(path, [:raw])
    end)

    fun.()
    collect(ref, [])
  end

  defp collect(ref, paths) do
    receive do
      {^ref, path} -> collect(ref, [path | paths])
    after
      0 -> paths
    end
  end

  @tag scenario: "coding-loop/FR-417/S5"
  test "a first reading of the base opens each file of the view once", %{dir: dir} do
    root = chain!(dir)
    counts = reads(fn -> tick(root) end) |> Enum.frequencies()

    for file <- ~w(.openspec.yaml tasks.md contract.yaml), i <- 1..8 do
      assert [{_path, 1}] =
               Enum.filter(counts, fn {path, _} ->
                 String.ends_with?(path, "/watch/openspec/changes/c#{i}/#{file}")
               end)
    end
  end

  @tag scenario: "coding-loop/FR-417/S6"
  test "a restarted watch parses the metadata of a changed change alone", %{dir: dir} do
    text = &"status: approved\npriority: #{&1}\n"
    cached = fn -> dir |> Path.join("yaml-cache/*.json") |> Path.wildcard() |> length() end

    for i <- 1..8, do: Gatehouse.OpenSpec.Metadata.parse(text.(i))
    assert cached.() == 8

    fresh = fn body ->
      Task.await(Task.async(fn -> Gatehouse.OpenSpec.Metadata.parse(body) end))
    end

    for path <- Path.wildcard(Path.join(dir, "yaml-cache/*.json")),
        do: File.write!(path, ~s({"kept":"yes"}))

    assert {:ok, %{"kept" => "yes"}} = fresh.(text.(1))
    assert {:ok, %{"priority" => 9}} = fresh.(text.(9))
  end
end
