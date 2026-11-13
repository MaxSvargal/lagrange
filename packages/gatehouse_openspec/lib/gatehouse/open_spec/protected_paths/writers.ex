defmodule Gatehouse.OpenSpec.ProtectedPaths.Writers do
  @moduledoc """
  The write targets of one command (`verification/FR-1209`): which of its
  argument words a writing command (`tee`, `cp`, `mv`, `rm`, `install`,
  `ln`, `touch`, `truncate`, `mkdir`, `rmdir`, `dd of=`, `sed -i`) changes.
  A target is `{text, expandable, kind}`; `:tree` means a directory holding
  read-only paths is also a hit.
  """

  @writers ~w(tee cp mv rm install ln touch truncate mkdir rmdir dd sed)

  @doc "The write targets of `name` run with the argument words `args`."
  def targets(name, args) when name in @writers do
    plain = Enum.reject(args, fn {t, _} -> t == "" end)
    {opts, files} = Enum.split_with(plain, fn {t, e} -> not e and String.starts_with?(t, "-") end)
    for_command(name, files, plain, Enum.map(opts, &elem(&1, 0)))
  end

  def targets(_name, _args), do: []

  defp for_command(name, files, _plain, _flags) when name in ~w(tee touch mkdir),
    do: kind(files, :write)

  defp for_command(name, files, _plain, _flags) when name in ~w(rm rmdir mv),
    do: kind(files, :tree)

  defp for_command("ln", files, _plain, _flags), do: kind(Enum.take(files, -1), :write)
  defp for_command("truncate", _files, plain, _flags), do: truncate(plain)
  defp for_command("dd", _files, plain, _flags), do: dd(plain)

  defp for_command("sed", _files, plain, flags),
    do: if(sed_in_place?(flags), do: sed_files(plain), else: [])

  defp for_command(_cp_or_install, files, plain, _flags), do: copy_target(files, plain)

  defp dd(args) do
    for {t, e} <- args, String.starts_with?(t, "of="), do: {String.slice(t, 3..-1//1), e, :write}
  end

  defp kind(words, kind), do: for({t, e} <- words, do: {t, e, kind})

  defp truncate(words),
    do:
      kind(
        Enum.drop_while(words, fn {t, _} -> String.starts_with?(t, "-") end)
        |> Enum.reject(fn {t, _} ->
          String.starts_with?(t, "-") or Regex.match?(~r/\A[0-9]+\z/, t)
        end),
        :write
      )

  defp copy_target(files, plain) do
    case Enum.find_index(plain, fn {t, _} -> t in ["-t", "--target-directory"] end) do
      nil ->
        kind(Enum.take(files, -1), :write)

      i ->
        case Enum.at(plain, i + 1) do
          {t, e} -> [{t, e, :write}]
          nil -> []
        end
    end
  end

  defp sed_in_place?(flags) do
    Enum.any?(flags, fn f ->
      f == "--in-place" or String.starts_with?(f, "--in-place=") or
        (not String.starts_with?(f, "--") and String.contains?(f, "i"))
    end)
  end

  # Every argument but the script is a file; the script is the first
  # non-option argument unless `-e` or `-f` gave it.
  defp sed_files(plain) do
    scripted? =
      Enum.any?(plain, fn {t, _} ->
        t in ["-e", "-f"] or String.starts_with?(t, "--expression")
      end)

    non_opts = Enum.reject(plain, fn {t, _} -> String.starts_with?(t, "-") end)
    files = if scripted?, do: non_opts, else: Enum.drop(non_opts, 1)
    kind(files, :write)
  end
end
