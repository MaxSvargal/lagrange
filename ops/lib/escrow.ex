defmodule Ops.Escrow do
  @moduledoc "Finds a value in a tracked secret escrow that is not sops ciphertext (`deployment/FR-016/S3`)."

  @doc """
  The `{file, key}` of every value under `secrets:` in the tracked
  `ops/secrets/*.sops.yaml` files of `root` that does not start with `ENC[`.
  """
  @spec plaintext(Path.t()) :: [{Path.t(), String.t()}]
  def plaintext(root) do
    {out, 0} = System.cmd("git", ["ls-files", "--", "ops/secrets"], cd: root)

    out
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.ends_with?(&1, ".sops.yaml"))
    |> Enum.flat_map(fn file -> root |> Path.join(file) |> File.read!() |> plaintext_in(file) end)
  end

  @doc "The same check over one file's text, naming it `file`."
  @spec plaintext_in(String.t(), Path.t()) :: [{Path.t(), String.t()}]
  def plaintext_in(text, file) do
    text
    |> String.split("\n")
    |> Enum.reduce({false, []}, fn line, {in_secrets?, found} ->
      cond do
        line == "secrets:" -> {true, found}
        Regex.match?(~r/^\S/, line) -> {false, found}
        in_secrets? -> {true, found ++ value_of(line, file)}
        true -> {false, found}
      end
    end)
    |> elem(1)
  end

  defp value_of(line, file) do
    case Regex.run(~r/^\s+("?)([^:"]+)\1:\s*(.*)$/, line) do
      [_, _, key, value] ->
        if String.starts_with?(String.trim(value, "\""), "ENC["), do: [], else: [{file, key}]

      _ ->
        []
    end
  end
end
