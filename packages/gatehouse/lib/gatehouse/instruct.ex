defmodule Gatehouse.Instruct do
  @moduledoc """
  Commits the index as a person's recorded instruction
  (`verification/FR-9135`), the commit `Gatehouse.Base.instruction/3` and
  `Gatehouse.Ceilings.by_person/3` read.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Ceilings, Person}

  @doc "Commits the index on HEAD with the instruction trailers and returns the new sha."
  @spec record(Path.t(), String.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def record(root, words, covers, opts) do
    person = Keyword.get_lazy(opts, :person, fn -> Person.git(root) end)

    with :ok <- actor(Keyword.fetch!(opts, :actor)),
         :ok <- present(String.trim(words), "--words"),
         :ok <- present(Enum.join(covers), "--covers"),
         :ok <- listed(root, person),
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

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, "git #{hd(args)} failed: " <> String.trim(out)}
    end
  end
end
