defmodule Gatehouse.CodeLinksFixture do
  @moduledoc "The compiler's records of a fixture project that no `mix` project compiles (`testing/FR-12202`)."

  alias Gatehouse.CodeLinks

  @script """
  [tracer, root, dir | files] = System.argv()
  Mix.start()
  ExUnit.start(autorun: false)
  [{tracer, _} | _] = Code.compile_file(tracer)
  sources = Enum.filter(files, &(Path.extname(&1) == ".ex"))
  {:ok, _, _} = Kernel.ParallelCompiler.compile(sources, return_diagnostics: true)
  tracer.start(root)
  Enum.each(files, &Code.require_file/1)
  Gatehouse.CodeLinks.Record.write(tracer.facts(), dir, :loaded)
  """

  @doc """
  Loads the sources and test files of the project at `root` and records them
  beside the pass store `store`. A project that does not load has no record.
  """
  def record(root, store) do
    root = Path.expand(root)

    files =
      for glob <- ["lib/**/*.ex", "test/**/*_test.exs", "packages/*/{lib,test}/**/*.{ex,exs}"],
          file <- Path.wildcard(Path.join(root, glob)),
          do: file

    # A file written in the second the trace starts may hold another text than the one traced.
    for file <- files, do: File.touch!(file, System.os_time(:second) - 10)

    ebin = Path.dirname(to_string(:code.which(CodeLinks)))
    tracer = Application.app_dir(:gatehouse, "priv/code_links/tracer.ex")

    System.cmd(
      "elixir",
      ["-pa", ebin, "-e", @script, "--", tracer, root, CodeLinks.dir(store) | files],
      cd: root,
      env: Gatehouse.Tests.ChildEnv.env(),
      stderr_to_stdout: true
    )
  end
end
