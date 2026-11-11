defmodule Gatehouse.Review.Finding do
  @moduledoc """
  One finding of `mix gatehouse.review` (`verification/FR-906`): the source
  and rule that raised it, the file and line it names, its claim, how the
  code fails, and a fix when the source knows one.
  """
  @moduledoc tier: :public

  @type source :: :blast | :mutant | :affected | :scope | :judge

  @type t :: %__MODULE__{
          source: source(),
          rule: String.t(),
          file: Path.t(),
          line: pos_integer(),
          claim: String.t(),
          failure: String.t(),
          fix: String.t() | nil
        }

  @enforce_keys [:source, :rule, :file, :line, :claim, :failure]
  defstruct [:source, :rule, :file, :line, :claim, :failure, fix: nil]

  @sources [:blast, :mutant, :affected, :scope, :judge]

  @doc "A finding from `fields`; raises on an unknown source, a line below 1 or an empty claim or failure."
  @spec new!(keyword() | map()) :: t()
  def new!(fields) do
    finding = struct!(__MODULE__, fields)

    cond do
      finding.source not in @sources ->
        raise ArgumentError, "a finding's source is one of #{inspect(@sources)}"

      not (is_integer(finding.line) and finding.line > 0) ->
        raise ArgumentError, "a finding's line is a positive integer: #{inspect(finding)}"

      blank?(finding.claim) or blank?(finding.failure) or blank?(finding.rule) ->
        raise ArgumentError, "a finding names its rule, claim and failure: #{inspect(finding)}"

      true ->
        finding
    end
  end

  defp blank?(text), do: not is_binary(text) or String.trim(text) == ""

  @doc "The finding as a JSON-ready map."
  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{} = f) do
    %{
      "source" => Atom.to_string(f.source),
      "rule" => f.rule,
      "file" => f.file,
      "line" => f.line,
      "claim" => f.claim,
      "failure" => f.failure,
      "fix" => f.fix
    }
  end
end
