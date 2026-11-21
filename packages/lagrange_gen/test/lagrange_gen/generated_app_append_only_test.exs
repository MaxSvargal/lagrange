defmodule LagrangeGen.GeneratedAppAppendOnlyTest do
  @moduledoc """
  `verification/FR-1292`: a generated product declares its append-only logs,
  ships a `merge=union` line for each, and runs the check in both ladders.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1292, a generated product whose declared log has no union line, or whose gates never run the check

  alias Gatehouse.AppendOnly.Attributes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @logs ["docs/agents/measurements.md", "openspec/lessons.tsv"]
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp write!(dir, files) do
    for {path, contents} <- files do
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end
  end

  @tag scenario: "verification/FR-1292/S1"
  test "a generated product's declared logs pass the check, and a removed line fails it",
       %{tmp_dir: dir} do
    files = LagrangeGen.Base.files("shop", "plain")
    {config, _binding} = Code.eval_string(files[".gatehouse.exs"])

    assert config[:append_only] == @logs

    assert files[".gitattributes"] =~
             "docs/agents/measurements.md merge=union\nopenspec/lessons.tsv merge=union\n"

    for gate <- [:precommit, :prepush],
        do: assert({:append_only, Attributes} in config[:gates][gate])

    write!(dir, files)
    write!(dir, Map.new(@logs, &{&1, "row\n"}))
    git!(dir, ["init", "-b", "main", "-q"])
    git!(dir, ["add", "-A"])
    git!(dir, @author ++ ["commit", "-q", "-m", "generated"])

    assert Attributes.findings(dir) == []

    File.write!(
      Path.join(dir, ".gitattributes"),
      String.replace(files[".gitattributes"], "openspec/lessons.tsv merge=union\n", "")
    )

    assert [finding] = Attributes.findings(dir)
    assert finding.file == "openspec/lessons.tsv"
    assert finding.message =~ "`openspec/lessons.tsv merge=union`"
  end
end
