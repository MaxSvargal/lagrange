defmodule Gatehouse.Instruct do
  @moduledoc """
  Commits the index as a person's recorded instruction
  (`verification/FR-9135`), the commit `Gatehouse.Base.instruction/3` and
  `Gatehouse.Ceilings.by_person/3` read.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Ceilings, Glob, Person}

  @approval_paths ["openspec/changes/*/contract.yaml", "openspec/specs/**"]
  @approval_probes ["openspec/changes/x/contract.yaml", "openspec/specs/x/spec.md"]

  @doc "Commits the index on HEAD with the instruction trailers and returns the new sha."
  @spec record(Path.t(), String.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def record(root, words, covers, opts) do
    person = Keyword.get_lazy(opts, :person, fn -> Person.git(root) end)

    with :ok <- actor(Keyword.fetch!(opts, :actor)),
         :ok <- present(String.trim(words), "--words"),
         :ok <- present(Enum.join(covers), "--covers"),
         :ok <- listed(root, person),
         :ok <- approval_free(covers),
         :ok <- covered(root, covers),
         {:ok, _} <-
           git(root, [
             "-c",
             "core.hooksPath=/dev/null",
             "commit",
             "-q",
             "--no-verify",
             "--allow-empty",
             "-m",
             message(words, covers, person)
           ]) do
      git(root, ["rev-parse", "HEAD"])
    end
  end

  @doc "The person's words and the covered globs of the arguments of `mix gatehouse.instruct`."
  @spec options([String.t()]) :: {String.t(), [String.t()]}
  def options(argv) do
    {opts, _rest, _invalid} = OptionParser.parse(argv, strict: [covers: :string, words: :string])

    {opts[:words] || "",
     String.split(opts[:covers] || "", ",", trim: true) |> Enum.map(&String.trim/1)}
  end

  @doc "Whether a commit of HEAD's history records these words for these paths."
  @spec recorded?(Path.t(), {String.t(), [String.t()]}) :: boolean()
  def recorded?(root, {words, covers}) do
    wanted = [
      "Instruction: " <> String.replace(words, "\n", " "),
      "Covers: " <> Enum.join(covers, ", ")
    ]

    greps = for line <- wanted, do: "--grep=" <> line

    with {:ok, bodies} <- git(root, ~w(log -F --all-match --format=%B%x00) ++ greps) do
      Enum.any?(String.split(bodies, <<0>>), &(wanted -- String.split(&1, "\n") == []))
    else
      _ -> false
    end
  end

  defp message(words, covers, person) do
    subject = words |> String.split("\n") |> hd() |> String.slice(0, 60)

    "Record a person's instruction: #{subject}\n\n" <>
      "Approved-By: person\nApproval-Rule: instruction\nPerson: #{person}\n" <>
      "Instruction: #{String.replace(words, "\n", " ")}\nCovers: #{Enum.join(covers, ", ")}\n"
  end

  defp actor(:person), do: :ok

  defp actor(actor),
    do:
      {:error,
       "the #{inspect(actor)} actor records no instruction; a person runs `mix gatehouse.instruct`"}

  defp present("", flag),
    do: {:error, "#{flag} is empty; give the person's words and the paths they cover"}

  defp present(_text, _flag), do: :ok

  defp listed(root, person) do
    if Person.email(person) in Ceilings.persons(root),
      do: :ok,
      else:
        {:error,
         "#{person} is not in `persons:` of .gatehouse.exs; only a listed person instructs"}
  end

  defp approval_free(covers) do
    case Enum.find(covers, &approval_path?/1) do
      nil ->
        :ok

      glob ->
        {:error,
         "--covers #{glob} reaches #{Enum.join(@approval_paths, " or ")}, which open only by " <>
           "an approval; run `mix gatehouse.openspec.approve CHANGE --commit`"}
    end
  end

  defp approval_path?(glob) do
    probe = String.replace(glob, ~r/\*\*|\*|\?|\{[^}]*\}/, "contract")
    Enum.any?(@approval_probes, &Glob.match?(glob, &1)) or Glob.match?(@approval_paths, probe)
  end

  defp covered(root, covers) do
    with {:ok, staged} <- git(root, ["diff", "--cached", "--name-only", "--no-renames"]) do
      case Enum.reject(String.split(staged, "\n", trim: true), &Glob.match?(covers, &1)) do
        [] ->
          :ok

        outside ->
          {:error,
           "staged #{Enum.join(outside, ", ")} lies outside --covers #{Enum.join(covers, ",")}; " <>
             "unstage it or name it in --covers"}
      end
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, "git #{hd(args)} failed: " <> String.trim(out)}
    end
  end
end
