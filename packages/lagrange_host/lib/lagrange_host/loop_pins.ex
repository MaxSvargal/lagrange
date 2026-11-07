defmodule LagrangeHost.LoopPins do
  @moduledoc """
  The tools a loop host installs, read from the `[tools]` table of the `mise.toml` at the
  declaring repository's root (`deployment/FR-248`).

  The playbook reads the same lines with one regular expression of its own, so a Mac's
  `mise install` and the host install one set of versions. This module reads every line of the
  table with that expression and refuses a line it does not read, naming the file, the line
  number and the line, so a person sees the line and not a template error. The file holds only
  `name = "version"` lines, the name optionally quoted, so no TOML library is needed.
  """

  @file_name "mise.toml"
  @pin ~S|^"?([A-Za-z0-9@/:._-]+)"?\s*=\s*"([^"]+)"$|

  @doc "The pattern of a `[tools]` line, as the playbook's lookup applies it."
  @spec pin_line() :: String.t()
  def pin_line, do: @pin

  defp path(root), do: Path.join(root, @file_name)

  @doc "`:ok`, or the refusal `read/1` gives, for a loop host; any other declaration reads no `mise.toml`."
  @spec check(LagrangeHost.config(), Path.t()) :: :ok | {:error, String.t()}
  def check(%{kind: :loop_host}, root) do
    with {:ok, _pins} <- read(root), do: :ok
  end

  def check(_config, _root), do: :ok

  @doc """
  The `{tool, version}` pairs of `root`'s `mise.toml` in file order, or the first refusal.
  A file without a `[tools]` table, or with an empty one, is refused: a loop host with no
  tool has nothing to install.
  """
  @spec read(Path.t()) :: {:ok, [{String.t(), String.t()}]} | {:error, String.t()}
  def read(root) do
    path = path(root)

    case File.read(path) do
      {:ok, text} -> pins(text, path)
      {:error, _} -> {:error, "#{path} is missing; a loop host installs the tools it pins"}
    end
  end

  defp pins(text, path) do
    lines = text |> String.split("\n") |> Enum.with_index(1)
    {found, _table} = Enum.reduce(lines, {[], nil}, &line/2)

    case Enum.reverse(found) do
      [] ->
        {:error, "#{path} has no tool under [tools]; a loop host installs the tools it pins"}

      found ->
        case Enum.find(found, &match?({:error, _, _}, &1)) do
          {:error, number, line} ->
            {:error,
             "#{path}, line #{number}: #{line} is not `name = \"version\"` with an optional " <>
               "quoted name, which is all the loop play reads from [tools]"}

          nil ->
            {:ok, for({:pin, tool, version} <- found, do: {tool, version})}
        end
    end
  end

  defp line({raw, number}, {tools, table}) do
    line = String.trim(raw)

    cond do
      line == "" or String.starts_with?(line, "#") ->
        {tools, table}

      String.starts_with?(line, "[") ->
        {tools, String.trim_trailing(line)}

      table != "[tools]" ->
        {tools, table}

      match = Regex.run(Regex.compile!(@pin), line) ->
        [_, tool, version] = match
        {[{:pin, tool, version} | tools], table}

      true ->
        {[{:error, number, line} | tools], table}
    end
  end
end
