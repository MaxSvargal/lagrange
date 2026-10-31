defmodule Lagrange.Hosting.HostPreconditions do
  @moduledoc """
  The boot check for host state the platform needs but never creates
  (`deployment/FR-034`): it reads, and a precondition that fails is named with
  the Ansible role that declares it. Nothing is written.
  """

  alias Lagrange.Hosting.Beam.Slice

  @cgroup_root "/sys/fs/cgroup"

  @type failure :: %{precondition: String.t(), role: String.t()}

  @doc "The failed preconditions, each with the role that declares it."
  @spec failures(keyword()) :: [failure()]
  def failures(opts \\ []) do
    root = Keyword.get(opts, :cgroup_root, @cgroup_root)
    slice = Keyword.get_lazy(opts, :slice, &Slice.name/0)

    case File.read(Path.join([root, Slice.cgroup_path(slice), "cgroup.controllers"])) do
      {:ok, controllers} ->
        if "memory" in String.split(controllers),
          do: [],
          else: [%{precondition: "#{slice} has no memory controller", role: "confinement"}]

      {:error, _} ->
        [%{precondition: "#{slice} is absent", role: "confinement"}]
    end
  end

  @doc "Raises naming each failed precondition and its role; `:ok` when none fails."
  @spec verify!(keyword()) :: :ok
  def verify!(opts \\ []) do
    case failures(opts) do
      [] ->
        :ok

      failed ->
        raise "the host refuses sandboxes: " <>
                Enum.map_join(
                  failed,
                  "; ",
                  &"#{&1.precondition} (declared by the Ansible role #{&1.role})"
                )
    end
  end
end
