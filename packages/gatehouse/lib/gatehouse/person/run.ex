defmodule Gatehouse.Person.Run do
  @moduledoc """
  A change's person steps run for an operator under the person's recorded
  standing grant (`Gatehouse.Estate.person_grant/1`, `coding-loop/FR-10302`):
  the person file's patch or `Command:`, `archive_ready`, `openspec archive`,
  `archive_index --write`, `openspec.check`, one commit whose `Approved-By`
  names the grant, and the push to the base's remote. The steps are a
  `Gatehouse.Person.Runbook`, so the run stops at the first failing one.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Person.Runbook

  @doc "The runbook lines for `change` in `root`, or the reason it cannot run."
  @spec lines(Path.t(), String.t(), keyword()) ::
          {:ok, [String.t()], String.t()} | {:error, String.t()}
  def lines(root, change, opts \\ []) do
    dir = Path.join([root, "openspec", "changes", change])

    with grant when is_binary(grant) <-
           opts[:grant] || Gatehouse.Estate.person_grant(root) ||
             {:error, "no standing grant recorded for this repository (estate person_delegate)"},
         true <- File.dir?(dir) || {:error, "no open change #{change}"},
         {:ok, first} <- file_step(dir, opts[:file]) do
      {remote, branch} = remote(Gatehouse.Base.ref(root))
      trailer = "Approved-By: person (standing grant #{grant})"

      {:ok,
       first ++
         [
           "check mix gatehouse.openspec.archive_ready #{change}",
           "check openspec archive #{change} --yes",
           "check mix gatehouse.openspec.archive_index --write",
           "check mix gatehouse.openspec.check",
           "check git add -A",
           ~s(commit "#{change}: archive" --trailer "#{trailer}"),
           "push #{remote} HEAD:#{branch}"
         ], grant}
    end
  end

  @doc "Runs the person steps of `change`; `:dry_run` reports them and runs nothing."
  @spec run(Path.t(), String.t(), (String.t() -> any()), keyword()) ::
          Runbook.result() | {:error, String.t()}
  def run(root, change, report, opts \\ []) do
    with {:ok, lines, grant} <- lines(root, change, opts) do
      if opts[:dry_run] do
        report.("dry run under standing grant #{grant}:")
        Enum.each(lines, &report.("  " <> &1))
        {:ok, 0}
      else
        with {:ok, book} <- Runbook.parse(Enum.join(["in " <> root | lines], "\n"), root),
             do:
               Runbook.run_book(book, change, report, Keyword.put(opts, :log, log(root, change)))
      end
    end
  end

  defp file_step(_dir, nil), do: {:ok, []}

  defp file_step(dir, file) do
    path = Path.expand(file, dir)

    cond do
      not File.regular?(path) ->
        {:error, "#{file}: no such person file in #{dir}"}

      String.ends_with?(path, ".patch") ->
        {:ok, ["check git apply #{inspect(path)}"]}

      true ->
        case Regex.run(~r/^Command:\s*(.+)$/m, File.read!(path), capture: :all_but_first) do
          [command] ->
            if command =~ ~r/^none\b/, do: {:ok, []}, else: {:ok, ["check " <> command]}

          nil ->
            {:error, "#{file}: no Command: line"}
        end
    end
  end

  defp remote(ref) do
    case String.split(ref, "/", parts: 2) do
      [remote, branch] -> {remote, branch}
      [branch] -> {"origin", branch}
    end
  end

  defp log(root, change) do
    {dir, 0} = System.cmd("git", ["rev-parse", "--absolute-git-dir"], cd: root)
    Path.join([String.trim(dir), "lagrange", "person-#{change}.log"])
  end
end
