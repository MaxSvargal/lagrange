if Mix.env() == :test do
  defmodule Lagrange.Hosting.Suite.RunMark do
    @moduledoc """
    What a run of this worktree created, so a later run can prove a leftover its own
    (`testing/FR-922`). `ex_sandbox` has no way to label a container with its worktree and
    a sandbox database carries nothing either, so a run writes each sandbox's name, before
    creating it, to a file of its own: `<build path>/sandbox_marks/<kind>/<os pid>`.

    A file's names are abandoned once its run has exited. A live pid is a concurrent run
    of this worktree, whatever its partition, and another worktree's marks are under its
    own build path. Names are unique, so a name found on a server is the one the run made
    there.
    """
    @moduledoc tier: :internal

    @typedoc "What a mark names: a sandbox database and role, or a Docker sandbox's id."
    @type kind :: :database | :container

    @database [:lagrange, :hosting, :data_store, :creating]
    @container [:ex_sandbox, :provision, :start]

    @doc "Starts marking what this run creates. Idempotent."
    @spec attach() :: :ok
    def attach do
      _attached_or_already =
        :telemetry.attach_many(
          __MODULE__,
          [@database, @container],
          &__MODULE__.handle_event/4,
          %{database: dir(:database), container: dir(:container)}
        )

      :ok
    end

    @doc "The directory holding `kind`'s marks for this worktree."
    @spec dir(kind()) :: Path.t()
    def dir(kind),
      do: Path.join([Path.expand(Mix.Project.build_path()), "sandbox_marks", to_string(kind)])

    @doc "The marks of `dir` whose run has exited, as `{file, names}`."
    @spec abandoned(Path.t()) :: [{Path.t(), [String.t()]}]
    def abandoned(dir) do
      with {:ok, files} <- File.ls(dir) do
        for file <- files,
            {pid, ""} <- [Integer.parse(file)],
            not alive?(pid),
            path = Path.join(dir, file),
            {:ok, body} <- [File.read(path)],
            do: {path, body |> String.split("\n", trim: true) |> Enum.uniq()}
      else
        {:error, _reason} -> []
      end
    end

    @doc false
    def handle_event(@database, _measurements, %{name: name}, dirs), do: mark(dirs.database, name)

    def handle_event(@container, _measurements, metadata, dirs) do
      if metadata.mechanism == ExSandbox.Mechanism.Docker,
        do: mark(dirs.container, metadata.sandbox_id)
    end

    # A mark that cannot be written leaves the name unproven, so it stays.
    defp mark(dir, name) do
      _made_or_not = File.mkdir_p(dir)
      _written_or_not = File.write(Path.join(dir, System.pid()), name <> "\n", [:append])
    end

    defp alive?(pid),
      do: match?({_, 0}, System.cmd("kill", ["-0", to_string(pid)], stderr_to_stdout: true))
  end
end
