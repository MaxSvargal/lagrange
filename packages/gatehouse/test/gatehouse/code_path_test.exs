# guards: platform/FR-213 and testing/FR-1186, the task names and step keys come from beam files, so no module load queues on the code server
defmodule Gatehouse.CodePathTest do
  # Not async: each test adds a directory to the VM's code path and reads
  # which modules the VM has loaded, both global to the VM.
  use ExUnit.Case, async: false

  alias Gatehouse.{PromptNames, StepKey}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Writes the beam of each module `source` defines into `dir` and unloads
  # it: once `on_path!/1` puts `dir` first on the code path, a module the
  # code server would load from there, not loaded yet.
  defp beams!(dir, file, source) do
    File.write!(file, source)

    for {module, binary} <- Code.compile_file(file) do
      File.write!(Path.join(dir, "#{module}.beam"), binary)
      :code.purge(module)
      true = :code.delete(module)
      :code.purge(module)
      module
    end
  end

  defp on_path!(dir) do
    true = Code.prepend_path(dir)
    on_exit(fn -> Code.delete_path(dir) end)
  end

  defp loaded(prefix) do
    for {module, _} <- :code.all_loaded(),
        String.starts_with?(Atom.to_string(module), prefix),
        into: MapSet.new(),
        do: module
  end

  @tag subject: "Gatehouse.PromptNames.tasks/0/loads-no-task-module"
  test "tasks/0 gives the names loading every task gives, and loads no task module", %{
    tmp_dir: tmp
  } do
    n = System.unique_integer([:positive])

    [task, _helper] =
      beams!(tmp, Path.join(tmp, "tasks.ex"), """
      defmodule Mix.Tasks.CodePathFixture#{n}.Run do
        def run(_argv), do: :ok
      end

      defmodule Mix.Tasks.CodePathFixture#{n}.Helper do
        def help, do: :ok
      end
      """)

    on_path!(tmp)
    before = loaded("Elixir.Mix.Tasks.")

    names = PromptNames.tasks()

    assert loaded("Elixir.Mix.Tasks.") == before
    refute :erlang.module_loaded(task)
    assert "code_path_fixture#{n}.run" in names
    refute "code_path_fixture#{n}.helper" in names

    Mix.Task.load_all()
    aliases = for {name, _} <- Mix.Project.config()[:aliases] || [], do: to_string(name)

    assert Enum.sort(names) ==
             Enum.sort(Enum.map(Mix.Task.all_modules(), &Mix.Task.task_name/1) ++ aliases)
  end

  @tag subject: "Gatehouse.StepKey.codes/1/reads-unloaded-modules-from-their-beams"
  test "codes/1 keys an unloaded module by its beam as by its loaded code, and loads none", %{
    tmp_dir: tmp
  } do
    n = System.unique_integer([:positive])
    gone = Path.join(tmp, "gone.ex")

    sourced =
      beams!(tmp, Path.join(tmp, "sourced.ex"), """
      defmodule Gatehouse.CodePathFixture#{n}.Sourced do
        def a, do: :a
      end
      """)

    unsourced =
      beams!(tmp, gone, """
      defmodule Gatehouse.CodePathFixture#{n}.Unsourced do
        def b, do: :b
      end
      """)

    File.rm!(gone)
    on_path!(tmp)
    fixtures = sourced ++ unsourced
    modules = Enum.sort(Application.spec(:gatehouse, :modules)) ++ fixtures
    Enum.each([StepKey, Gatehouse.CodePath], &Code.ensure_loaded!/1)
    unloaded = Enum.reject(modules, &:erlang.module_loaded/1)

    codes = StepKey.codes(modules)

    assert Enum.filter(unloaded, &:erlang.module_loaded/1) == []
    assert Enum.all?(fixtures, &is_binary(codes[&1]))

    # The oracle: the code of each module once loaded, as before. One batch
    # load is one code-server request, not one per module.
    :ok = :code.ensure_modules_loaded(unloaded)
    assert codes == Map.new(modules, &{&1, loaded_code(&1)})
    assert codes[hd(unsourced)] == hd(unsourced).module_info(:md5)
  end

  defp loaded_code(module) do
    {:module, _} = Code.ensure_loaded(module)

    with source when is_list(source) <- module.module_info(:compile)[:source],
         {:ok, text} <- File.read(source) do
      :crypto.hash(:sha256, text)
    else
      _ -> module.module_info(:md5)
    end
  end
end
