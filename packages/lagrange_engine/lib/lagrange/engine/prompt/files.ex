defmodule Lagrange.Engine.Prompt.Files do
  @moduledoc """
  The prompt registry as files beside the profile layers
  (`admin-console/FR-029`): `mix lagrange.config.export` writes `prompts/`,
  one Markdown file per subject, and `mix lagrange.config.import` reads it
  back before the layers, so a layer may name a version the same import
  publishes (`Lagrange.Engine.Profiles.Files`).

  A file holds the subject's newest version, or its shipped text when it
  has none, split by the markers a shipped `method.md` uses:

      <!-- identity -->
      You are the Coder ...
      <!-- prompt: plan -->
      Before writing any code ...

  Import publishes a version of each subject whose file differs from what
  it holds now, trailing whitespace aside, through the admin's action, so
  the same validation and audit apply. Every file is validated first: one
  refusal publishes nothing and names the subject.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Prompt.Publish
  alias Lagrange.Engine.Prompt.Subject

  @dir "prompts"
  @identity "<!-- identity -->"
  @marker ~r/^<!-- prompt: ([a-z_]+) -->$/m

  @doc "Writes each subject's current text under `dir/prompts/`."
  @spec export(Path.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def export(dir) do
    root = Path.join(dir, @dir)
    File.mkdir_p!(root)
    now = current()

    written =
      for subject <- Subject.all() do
        path = Path.join(root, subject <> ".md")
        File.write!(path, render(Map.get(now, subject) || Subject.shipped(subject)))
        "prompts -- wrote #{Path.relative_to_cwd(path)}"
      end

    {:ok, written}
  rescue
    error in File.Error -> {:error, "prompts -- #{Exception.message(error)}"}
  end

  @doc """
  Publishes, as `operator` with `note`, a version of each subject whose
  file under `dir/prompts/` differs from its current text.
  """
  @spec import(Path.t(), struct(), String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def import(dir, operator, note) do
    with {:ok, files} <- read(dir) do
      now = current()

      changed =
        Enum.reject(files, fn {subject, text} ->
          same?(text, Map.get(now, subject) || Subject.shipped(subject))
        end)

      with :ok <- validate(changed), do: publish(changed, operator, note)
    end
  end

  defp current do
    [authorize?: false]
    |> Engine.current_prompt_versions!()
    |> Map.new(&{&1.subject, %{identity: &1.identity, methods: &1.methods}})
  end

  defp render(%{identity: identity, methods: methods}) do
    identity = if identity, do: [@identity, "\n", ensure_newline(identity)], else: []

    calls =
      for {call, text} <- Enum.sort_by(methods, &elem(&1, 0)),
          do: ["<!-- prompt: #{call} -->\n", ensure_newline(text)]

    IO.iodata_to_binary([identity | calls])
  end

  defp ensure_newline(text), do: if(String.ends_with?(text, "\n"), do: text, else: text <> "\n")

  defp same?(file, now) do
    normal(file.identity) == normal(now.identity) and
      Map.new(file.methods, fn {call, text} -> {call, normal(text)} end) ==
        Map.new(now.methods, fn {call, text} -> {to_string(call), normal(text)} end)
  end

  defp normal(nil), do: nil
  defp normal(text), do: String.trim(text)

  defp after_marker("\n" <> text), do: text
  defp after_marker(text), do: text

  defp read(dir) do
    dir
    |> Path.join(@dir)
    |> Path.join("*.md")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.reduce_while({:ok, []}, fn path, {:ok, acc} ->
      subject = Path.basename(path, ".md")

      case parse(File.read!(path)) do
        {:ok, text} -> {:cont, {:ok, acc ++ [{subject, text}]}}
        {:error, why} -> {:halt, {:error, "prompts -- #{Path.relative_to_cwd(path)}: #{why}"}}
      end
    end)
  end

  @doc false
  @spec parse(String.t()) :: {:ok, map()} | {:error, String.t()}
  def parse(source) do
    {identity, rest} =
      case String.split(source, @identity <> "\n", parts: 2) do
        [_before, after_identity] -> split_identity(after_identity)
        [_none] -> {nil, source}
      end

    methods =
      @marker
      |> Regex.split(rest, include_captures: true, trim: true)
      |> Enum.drop_while(&(not Regex.match?(@marker, &1)))
      |> Enum.chunk_every(2)
      |> Map.new(fn
        [marker, text] -> {call(marker), after_marker(text)}
        [marker] -> {call(marker), ""}
      end)

    if methods == %{},
      do: {:error, "names no call: each starts with `<!-- prompt: CALL -->`"},
      else: {:ok, %{identity: identity, methods: methods}}
  end

  defp split_identity(text) do
    case Regex.run(@marker, text, return: :index) do
      [{at, _length} | _] ->
        {binary_part(text, 0, at), binary_part(text, at, byte_size(text) - at)}

      nil ->
        {text, ""}
    end
  end

  defp call(marker), do: @marker |> Regex.run(marker) |> List.last()

  defp validate(changed) do
    Enum.find_value(changed, :ok, fn {subject, text} ->
      case Publish.problems(subject, text.identity, text.methods) do
        [] ->
          nil

        problems ->
          said = Enum.map_join(problems, "; ", fn {field, why} -> "#{field}: #{why}" end)
          {:error, "prompts -- #{subject} was refused, nothing was published: #{said}"}
      end
    end)
  end

  defp publish([], _operator, _note), do: {:ok, ["prompts -- nothing differs; nothing published"]}

  defp publish(changed, operator, note) do
    Enum.reduce_while(changed, {:ok, []}, fn {subject, text}, {:ok, lines} ->
      attrs = %{subject: subject, identity: text.identity, methods: text.methods, note: note}

      case Engine.publish_prompt_version(attrs, actor: operator) do
        {:ok, row} ->
          {:cont, {:ok, lines ++ ["prompts -- published #{subject} as v#{row.version}"]}}

        {:error, error} ->
          {:halt, {:error, "prompts -- #{subject} was refused: #{Exception.message(error)}"}}
      end
    end)
  end
end
