defmodule Gatehouse.OpenSpec.Land.Main do
  @moduledoc """
  The one record of a repository's `main` (`coding-loop/FR-1968`, design D3
  of `make-the-land-queue-the-one-landing-path`): `main.json` in the land
  queue's directory holds the last full prove of `main`, its `"sha"`,
  `"state"` (`"green"` or `"red"`), the red `"steps"`, the failing `"tests"`,
  the `"log"` and the `"green_sha"`, the last sha proved green. Only the prove
  of `main` writes it (`write/2`), which says whether the write opened,
  kept or closed the repository's `main-red` item. `base/1` turns it into
  the verdict fields `Gatehouse.OpenSpec.Land.Split.red/4` reads.
  """
  @moduledoc tier: :internal

  @file_name "main.json"

  @type main_record :: %{optional(String.t()) => term()}

  @doc "The record's path in the queue directory `dir`."
  @spec path(Path.t()) :: Path.t()
  def path(dir), do: Path.join(dir, @file_name)

  @doc "The record in `dir`, or nil when none is written or it does not parse."
  @spec read(Path.t()) :: main_record() | nil
  def read(dir) do
    with {:ok, text} <- File.read(path(dir)),
         {:ok, %{} = record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  @doc """
  Writes the prove of `main` at `prove["sha"]` (`"state"`, `"steps"`,
  `"tests"`, `"log"`) as the record of `dir`, carrying the last green sha.
  Returns `:opened` when it turns the record red or adds a red step or test,
  `:closed` when it turns a red record green, and `:kept` otherwise.
  """
  @spec write(Path.t(), main_record()) :: :opened | :kept | :closed
  def write(dir, prove) do
    old = read(dir)
    red? = prove["state"] == "red"

    record = %{
      "sha" => prove["sha"],
      "state" => if(red?, do: "red", else: "green"),
      "steps" => if(red?, do: prove["steps"] || [], else: []),
      "tests" => if(red?, do: prove["tests"] || [], else: []),
      "log" => prove["log"],
      "green_sha" => if(red?, do: old && old["green_sha"], else: prove["sha"])
    }

    File.mkdir_p!(dir)
    temporary = path(dir) <> ".#{System.pid()}.tmp"
    File.write!(temporary, JSON.encode!(record))
    File.rename!(temporary, path(dir))
    change(old, record)
  end

  defp change(old, %{"state" => "green"}), do: if(red?(old), do: :closed, else: :kept)

  defp change(old, record),
    do: if(red?(old) and new_red(old, record) == [], do: :kept, else: :opened)

  defp red?(record), do: match?(%{"state" => "red"}, record)

  defp new_red(old, record),
    do: (record["steps"] -- old["steps"]) ++ (record["tests"] -- old["tests"])

  @doc """
  The verdict fields of a red record: `"base_red"`, `"base_tests"` and
  `"base_sha"`; an empty map for a green or missing one.
  """
  @spec base(main_record() | nil) :: map()
  def base(%{"state" => "red"} = record),
    do: %{
      "base_red" => record["steps"],
      "base_tests" => record["tests"],
      "base_sha" => record["sha"]
    }

  def base(_record), do: %{}
end
