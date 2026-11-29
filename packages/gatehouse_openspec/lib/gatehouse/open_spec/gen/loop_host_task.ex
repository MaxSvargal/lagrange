defmodule Gatehouse.OpenSpec.Gen.LoopHostTask do
  @moduledoc """
  A `loop_host` role task (`mix lagrange.gen.loop_host_task`): the task file,
  a service and a timer template, a play test with the stub `mix` and a
  failing body, and a `deployment` requirement line in the named change.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Gen

  @role "packages/lagrange_host/priv/ansible/roles/loop_host"

  @doc false
  def plan(name, opts) do
    key = Gen.snake(name)
    unit = "lagrange-" <> Gen.kebab(name)

    with {:ok, [id]} <- Gen.ids("deployment", 1, opts) do
      {:ok,
       %{
         files: [
           {"#{@role}/tasks/#{key}.yml", tasks(key, unit)},
           {"#{@role}/templates/#{unit}.service.j2", service(unit)},
           {"#{@role}/templates/#{unit}.timer.j2", timer(unit)},
           {"packages/lagrange_host/test/loop_host_#{key}_test.exs", test(key, unit, id)}
         ],
         left: [
           "add `- ansible.builtin.import_tasks: #{key}.yml` to #{@role}/tasks/main.yml",
           "#{key}.yml: the real destination and ownership; the service: the real ExecStart; the timer: the real schedule",
           "the test: the play with its stub bins, a second play that changes nothing",
           "write requirement #{id} in your change spec and key it in contract.yaml",
           "a converge installs it: the role change reaches hosts by a `loop_host` converge"
         ],
         spec:
           if(opts[:change],
             do:
               {"openspec/changes/#{opts[:change]}/specs/deployment/spec.md",
                Gen.requirement(
                  id,
                  "the loop host runs #{unit}",
                  "The `loop_host` role SHALL install `#{unit}` as a timer and service."
                )}
           )
       }, [id]}
    end
  end

  defp tasks(key, unit) do
    """
    # TODO: one line naming what #{key} does and the requirement that asks for it.
    - name: The #{key} service and timer
      ansible.builtin.template:
        src: "{{ item }}.j2"
        dest: "/etc/systemd/system/{{ item }}"
        owner: root
        group: root
        mode: "0644"
      loop: ["#{unit}.service", "#{unit}.timer"]
      notify: Reload systemd
    """
  end

  defp service(unit) do
    "[Unit]\nDescription=#{unit} (TODO)\n\n[Service]\nType=oneshot\nExecStart=/bin/true\n"
  end

  defp timer(unit) do
    "[Unit]\nDescription=#{unit} timer\n\n[Timer]\nOnCalendar=daily\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n"
  end

  defp test(key, unit, id) do
    """
    # protects: #{id}/S1 TODO what the #{key} task guarantees
    defmodule LagrangeHost.LoopHost#{Gen.camel(key)}Test do
      use ExUnit.Case, async: true

      @moduletag :local_play
      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

      @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")

      @tag scenario: "#{id}/S1"
      test "the role installs #{unit}" do
        assert File.exists?(Path.join(@role, "tasks/#{key}.yml"))
        assert File.exists?(Path.join(@role, "templates/#{unit}.timer.j2"))
        flunk("body not written: #{id}/S1")
      end
    end
    """
  end
end
