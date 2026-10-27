defmodule Lagrange.Engine.Executor.Recording.Secrets do
  @moduledoc """
  The deny-list a recording is redacted by before it is stored and checked
  against before it is exported (`agents/FR-422`): credential shapes, and the
  exact values of the credentials the platform hands a harness.
  """
  @moduledoc tier: :internal

  @redaction "[REDACTED]"
  @env_names ~w(ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN OPENAI_API_KEY GITHUB_TOKEN)
  @shortest_value 10

  @patterns [
    ~r/sk-ant-[A-Za-z0-9_\-]{8,}/,
    ~r/sk-[A-Za-z0-9]{32,}/,
    ~r/gh[pousr]_[A-Za-z0-9]{20,}/,
    ~r/AKIA[0-9A-Z]{16}/,
    ~r/xox[abpr]-[A-Za-z0-9\-]{10,}/,
    ~r/-----BEGIN [A-Z ]*PRIVATE KEY-----/,
    ~r/(?i)bearer\s+[A-Za-z0-9_\-\.=]{20,}/
  ]

  @doc "The marker a redacted value is replaced by."
  @spec redaction() :: String.t()
  def redaction, do: @redaction

  @doc "`lines` with every deny-listed value replaced by the marker."
  @spec redact([String.t()]) :: [String.t()]
  def redact(lines) when is_list(lines), do: Enum.map(lines, &redact_line(&1, values()))

  @doc "The 1-based numbers of the lines in `lines` that hold a deny-listed value."
  @spec scan([String.t()]) :: [pos_integer()]
  def scan(lines) when is_list(lines) do
    values = values()

    for {line, number} <- Enum.with_index(lines, 1),
        is_binary(line) and denied?(line, values),
        do: number
  end

  defp redact_line(line, values) when is_binary(line) do
    exact = Enum.reduce(values, line, &String.replace(&2, &1, @redaction))
    Enum.reduce(@patterns, exact, &Regex.replace(&1, &2, @redaction))
  end

  defp redact_line(line, _values), do: line

  defp denied?(line, values),
    do:
      Enum.any?(values, &String.contains?(line, &1)) or
        Enum.any?(@patterns, &Regex.match?(&1, line))

  defp values do
    @env_names
    |> Enum.map(&System.get_env/1)
    |> Enum.filter(&(is_binary(&1) and byte_size(&1) >= @shortest_value))
    |> Enum.sort_by(&byte_size/1, :desc)
  end
end
