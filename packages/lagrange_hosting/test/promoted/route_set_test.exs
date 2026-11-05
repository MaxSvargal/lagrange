defmodule Lagrange.Hosting.Promoted.RouteSetTest do
  @moduledoc """
  Promoted out of the archived change `finish-a-publish-when-the-router-is-slow`.

  A reconcile pass leaves the edge holding exactly the platform's current
  routes, changes them in one step, and never touches a route it did not
  install.

  ## The proxy is a fake that keeps a configuration, not a request log

  What is graded is what the proxy would route, after every write it accepts,
  not which admin calls were made. The fake below holds a Caddy-shaped JSON
  configuration and applies the admin API's documented verbs to it:
  `GET`/`POST`/`PUT`/`PATCH`/`DELETE` on `/config/<path>` and `/id/<id>/<path>`,
  and `POST /load`. It rejects a write that would leave two objects with the same
  `@id`, as Caddy does. After each accepted write it records which hostnames
  are routed and where. So an implementation may use any of those verbs; what it
  cannot do is leave a hostname unrouted between two writes, leave a stale one,
  or move the Caddyfile's routes.

  A hostname counts as routed when a host matcher naming it sits in a top-level
  route BEFORE the catch-all. A route appended after the catch-all is never
  reached (`Lagrange.Hosting.Routing.CaddyClient`, R12), so it is not counted.

  The reconciler is started the way `caddy_reconciler_test.exs` starts it: its
  own name, a stub source, and the fake's socket as `client_opts`.
  """
  use ExUnit.Case, async: true

  alias __MODULE__.FakeAdmin

  alias Lagrange.Hosting.Routing.CaddyClient
  alias Lagrange.Hosting.Routing.CaddyReconciler

  # The Caddyfile's own routes, as the adapter emits them: no `@id`. The first
  # serves the platform's host; the last is the catch-all.
  @platform_route %{
    "match" => [%{"host" => ["axonn.test"]}],
    "handle" => [%{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => "127.0.0.1:4000"}]}],
    "terminal" => true
  }
  @catch_all %{
    "handle" => [%{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => "127.0.0.1:4000"}]}]
  }

  defmodule Source do
    @moduledoc false
    def put(routes), do: :persistent_term.put({__MODULE__, :routes}, routes)
    def routes, do: :persistent_term.get({__MODULE__, :routes}, [])
  end

  setup do
    path = Path.join("/tmp", "axr-#{System.unique_integer([:positive])}.sock")
    on_exit(fn -> File.rm(path) end)

    fake = start_supervised!({FakeAdmin, path: path, routes: []})

    on_exit(fn -> :persistent_term.erase({Source, :routes}) end)

    %{socket: path, fake: fake}
  end

  describe "routing/FR-049/S1" do
    @describetag scenario: "routing/FR-049/S1"

    test "after a pass the edge routes exactly the source's hostnames, a stale one removed",
         ctx do
      seed(ctx, [@platform_route, @catch_all])

      Source.put([
        route("a.example.com", "10.0.0.1:4000"),
        route("b.example.com", "10.0.0.2:4000")
      ])

      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      assert routed(ctx) == %{
               "a.example.com" => "10.0.0.1:4000",
               "b.example.com" => "10.0.0.2:4000"
             }

      # b is released, a moves, c arrives.
      Source.put([
        route("a.example.com", "10.0.0.9:4000"),
        route("c.example.com", "10.0.0.3:4000")
      ])

      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      assert routed(ctx) == %{
               "a.example.com" => "10.0.0.9:4000",
               "c.example.com" => "10.0.0.3:4000"
             },
             "a released hostname kept its route, or a moved one kept its old upstream"
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/pass-after-proxy-lost-its"
    test "a pass after the proxy lost its runtime routes restores them", ctx do
      seed(ctx, [@platform_route, @catch_all])
      Source.put([route("a.example.com", "10.0.0.1:4000")])
      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      # A proxy restart: the runtime configuration is back to the Caddyfile's.
      seed(ctx, [@platform_route, @catch_all])
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      assert routed(ctx) == %{"a.example.com" => "10.0.0.1:4000"}
    end
  end

  describe "routing/FR-049/S2" do
    @describetag scenario: "routing/FR-049/S2"

    test "no hostname routed before and after a pass is unrouted at any write in between", ctx do
      seed(ctx, [@platform_route, @catch_all])

      kept = for n <- 1..20, do: route("h#{n}.example.com", "10.0.1.#{n}:4000")
      Source.put(kept ++ [route("gone.example.com", "10.0.2.1:4000")])
      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      FakeAdmin.reset_history(ctx.fake)
      Source.put(kept ++ [route("new.example.com", "10.0.2.2:4000")])
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      history = FakeAdmin.history(ctx.fake)
      assert history != [], "the pass wrote nothing"

      for {snapshot, n} <- Enum.with_index(history, 1), %{hostname: host} <- kept do
        assert Map.has_key?(snapshot, host),
               "#{host} had no route after write #{n} of #{length(history)}"
      end
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/steady-state-pass-is-one"
    test "a steady-state pass is one write, however many hostnames there are", ctx do
      seed(ctx, [@platform_route, @catch_all])
      Source.put(for n <- 1..20, do: route("h#{n}.example.com", "10.0.1.#{n}:4000"))
      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      FakeAdmin.reset_history(ctx.fake)
      Source.put(for n <- 2..21, do: route("h#{n}.example.com", "10.0.1.#{n}:4000"))
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      assert length(FakeAdmin.history(ctx.fake)) == 1
    end
  end

  describe "routing/FR-049/S3" do
    @describetag scenario: "routing/FR-049/S3"

    test "the Caddyfile's routes stay, unchanged and in order, after the platform's", ctx do
      seed(ctx, [@platform_route, @catch_all])
      Source.put([route("a.example.com", "10.0.0.1:4000")])
      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)
      Source.put([])
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      routes = FakeAdmin.routes(ctx.fake)
      tail = Enum.take(routes, -2)
      assert tail == [@platform_route, @catch_all]
      assert routed(ctx) == %{}
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/routes-older-release-installed-one"
    test "routes an older release installed one per hostname are replaced, not duplicated", ctx do
      legacy = %{
        "@id" => CaddyClient.route_id("old.example.com"),
        "match" => [%{"host" => ["old.example.com"]}],
        "handle" => [
          %{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => "10.0.9.9:4000"}]}
        ],
        "terminal" => true
      }

      seed(ctx, [legacy, @platform_route, @catch_all])
      Source.put([route("a.example.com", "10.0.0.1:4000")])
      pid = reconciler(ctx)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)
      assert {:ok, _} = CaddyReconciler.reconcile(pid)

      assert routed(ctx) == %{"a.example.com" => "10.0.0.1:4000"}

      assert Enum.take(FakeAdmin.routes(ctx.fake), -2) == [
               @platform_route,
               @catch_all
             ]
    end
  end

  # --- helpers ----------------------------------------------------------------

  defp route(hostname, upstream), do: %{hostname: hostname, upstream: upstream}

  defp reconciler(ctx) do
    start_supervised!(
      {CaddyReconciler,
       name: :"contract_reconciler_#{System.unique_integer([:positive])}",
       source: Source,
       interval: :timer.hours(1),
       client_opts: [admin_socket: ctx.socket]}
    )
  end

  defp seed(ctx, routes), do: FakeAdmin.seed(ctx.fake, routes)

  defp routed(ctx), do: FakeAdmin.routed(ctx.fake)

  # --- the fake proxy ---------------------------------------------------------

  defmodule FakeAdmin do
    @moduledoc false
    use GenServer

    @catch_all %{
      "handle" => [
        %{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => "127.0.0.1:4000"}]}
      ]
    }

    def start_link(opts), do: GenServer.start_link(__MODULE__, opts)
    def seed(pid, routes), do: GenServer.call(pid, {:seed, routes})
    def routes(pid), do: GenServer.call(pid, :routes)
    def routed(pid), do: GenServer.call(pid, :routed)
    def history(pid), do: GenServer.call(pid, :history)
    def reset_history(pid), do: GenServer.call(pid, :reset_history)

    @impl true
    def init(opts) do
      path = Keyword.fetch!(opts, :path)

      {:ok, listen} =
        :gen_tcp.listen(0, [
          {:ifaddr, {:local, path}},
          :binary,
          {:packet, :http_bin},
          {:active, false},
          {:reuseaddr, true}
        ])

      me = self()
      spawn_link(fn -> accept_loop(listen, me) end)

      {:ok, %{config: config(Keyword.get(opts, :routes, [])), history: [], listen: listen}}
    end

    @impl true
    def handle_call({:seed, routes}, _from, state),
      do: {:reply, :ok, %{state | config: config(routes)}}

    def handle_call(:routes, _from, state),
      do:
        {:reply, get_in(state.config, path_of(["apps", "http", "servers", "srv0", "routes"])),
         state}

    def handle_call(:routed, _from, state), do: {:reply, routed_of(state.config), state}
    def handle_call(:history, _from, state), do: {:reply, Enum.reverse(state.history), state}
    def handle_call(:reset_history, _from, state), do: {:reply, :ok, %{state | history: []}}

    def handle_call({:request, method, path, body}, _from, state) do
      case apply_request(state.config, method, path, body) do
        {:read, status, value} ->
          {:reply, {status, value}, state}

        {:write, config} ->
          if duplicate_ids?(config) do
            {:reply, {400, %{"error" => "duplicate ID"}}, state}
          else
            state = %{state | config: config, history: [routed_of(config) | state.history]}
            {:reply, {200, nil}, state}
          end

        {:error, status} ->
          {:reply, {status, %{"error" => "#{status}"}}, state}
      end
    end

    defp config(routes),
      do: %{"apps" => %{"http" => %{"servers" => %{"srv0" => %{"routes" => routes}}}}}

    # -- routed hostnames, read the way the proxy reads them --------------------

    defp routed_of(config) do
      routes = get_in(config, path_of(["apps", "http", "servers", "srv0", "routes"])) || []

      routes
      |> Enum.take_while(&(&1 != @catch_all))
      |> Enum.flat_map(&hosts/1)
      |> Enum.reject(fn {host, _} -> host == "axonn.test" end)
      |> Enum.reverse()
      |> Map.new()
    end

    # Every {host, upstream} a route answers, the first match winning. A host
    # matcher on the route itself names its hosts; a subroute's inner routes
    # name theirs.
    defp hosts(route) do
      own = for %{"host" => hs} <- Map.get(route, "match", []), h <- hs, do: h
      dial = dial(route)

      inner =
        for %{"handler" => "subroute", "routes" => rs} <- Map.get(route, "handle", []),
            r <- rs,
            pair <- hosts(r),
            do: pair

      case own do
        [] -> inner
        hs -> Enum.map(hs, &{&1, dial})
      end
    end

    defp dial(route) do
      route
      |> Map.get("handle", [])
      |> Enum.find_value(fn
        %{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => d} | _]} -> d
        %{"handler" => "subroute", "routes" => rs} -> Enum.find_value(rs, &dial/1)
        _ -> nil
      end)
    end

    # -- the admin API's verbs over a JSON tree ----------------------------------

    defp apply_request(_config, :POST, "/load", body) when is_map(body), do: {:write, body}

    defp apply_request(config, method, "/id/" <> rest, body) do
      [id | tail] = String.split(rest, "/", trim: true)

      case find_id(config, id, []) do
        nil -> {:error, 404}
        prefix -> apply_path(config, method, prefix ++ tail, body)
      end
    end

    defp apply_request(config, method, "/config" <> rest, body),
      do: apply_path(config, method, String.split(rest, "/", trim: true), body)

    defp apply_request(_config, _method, _path, _body), do: {:error, 404}

    defp apply_path(config, :GET, segments, _body) do
      case fetch(config, segments) do
        {:ok, value} -> {:read, 200, value}
        :error -> {:error, 404}
      end
    end

    defp apply_path(config, method, segments, body) do
      case mutate(config, segments, method, body) do
        {:ok, config} -> {:write, config}
        {:error, status} -> {:error, status}
      end
    end

    defp fetch(value, []), do: {:ok, value}

    defp fetch(map, [key | rest]) when is_map(map) do
      case Map.fetch(map, key) do
        {:ok, v} -> fetch(v, rest)
        :error -> :error
      end
    end

    defp fetch(list, [index | rest]) when is_list(list) do
      case Integer.parse(index) do
        {i, ""} when i >= 0 and i < length(list) -> fetch(Enum.at(list, i), rest)
        _ -> :error
      end
    end

    defp fetch(_, _), do: :error

    # The last segment is where the verb acts; everything before it must exist.
    defp mutate(container, [last], method, body), do: act(container, last, method, body)

    defp mutate(map, [key | rest], method, body) when is_map(map) do
      with {:ok, child} <- Map.fetch(map, key) |> ok_or(404),
           {:ok, child} <- mutate(child, rest, method, body),
           do: {:ok, Map.put(map, key, child)}
    end

    defp mutate(list, [index | rest], method, body) when is_list(list) do
      with {:ok, i} <- index(list, index, 0),
           {:ok, child} <- mutate(Enum.at(list, i), rest, method, body),
           do: {:ok, List.replace_at(list, i, child)}
    end

    defp mutate(_, [], :POST, body), do: {:ok, body}
    defp mutate(_, _, _, _), do: {:error, 404}

    # Target is a key of an object, or an index / "..." of an array.
    defp act(map, key, method, body) when is_map(map) do
      case {method, Map.has_key?(map, key), Map.get(map, key)} do
        {:POST, true, list} when is_list(list) -> {:ok, Map.put(map, key, append(list, body))}
        {:POST, _, _} -> {:ok, Map.put(map, key, body)}
        {:PUT, false, _} -> {:ok, Map.put(map, key, body)}
        {:PUT, true, _} -> {:error, 409}
        {:PATCH, true, _} -> {:ok, Map.put(map, key, body)}
        {:DELETE, true, _} -> {:ok, Map.delete(map, key)}
        _ -> {:error, 404}
      end
    end

    defp act(list, "...", :POST, body) when is_list(list) and is_list(body),
      do: {:ok, list ++ body}

    defp act(list, index, method, body) when is_list(list) do
      case {method, index(list, index, if(method == :PUT, do: 1, else: 0))} do
        {:PUT, {:ok, i}} -> {:ok, List.insert_at(list, i, body)}
        {:PATCH, {:ok, i}} -> {:ok, List.replace_at(list, i, body)}
        {:DELETE, {:ok, i}} -> {:ok, List.delete_at(list, i)}
        {:POST, {:ok, i}} -> {:ok, List.replace_at(list, i, body)}
        _ -> {:error, 404}
      end
    end

    defp act(_, _, _, _), do: {:error, 404}

    defp append(list, body) when is_list(body), do: list ++ body
    defp append(list, body), do: list ++ [body]

    # `slack` is 1 for an insert, which may name the index one past the end.
    defp index(list, index, slack) do
      case Integer.parse(index) do
        {i, ""} when i >= 0 and i < length(list) + slack -> {:ok, i}
        _ -> {:error, 404}
      end
    end

    defp ok_or({:ok, v}, _), do: {:ok, v}
    defp ok_or(:error, status), do: {:error, status}

    defp find_id(%{"@id" => id}, id, path), do: Enum.reverse(path)

    defp find_id(map, id, path) when is_map(map),
      do: Enum.find_value(map, fn {k, v} -> find_id(v, id, [k | path]) end)

    defp find_id(list, id, path) when is_list(list) do
      list
      |> Enum.with_index()
      |> Enum.find_value(fn {v, i} -> find_id(v, id, [Integer.to_string(i) | path]) end)
    end

    defp find_id(_, _, _), do: nil

    defp duplicate_ids?(config) do
      ids = collect_ids(config)
      length(ids) != length(Enum.uniq(ids))
    end

    defp collect_ids(map) when is_map(map) do
      own = if id = Map.get(map, "@id"), do: [id], else: []
      own ++ Enum.flat_map(map, fn {_k, v} -> collect_ids(v) end)
    end

    defp collect_ids(list) when is_list(list), do: Enum.flat_map(list, &collect_ids/1)
    defp collect_ids(_), do: []

    defp path_of(keys), do: Enum.map(keys, &Access.key(&1))

    # -- HTTP over the unix socket ---------------------------------------------

    defp accept_loop(listen, server) do
      case :gen_tcp.accept(listen) do
        {:ok, socket} ->
          serve(socket, server)
          accept_loop(listen, server)

        {:error, _closed} ->
          :ok
      end
    end

    defp serve(socket, server) do
      with {:ok, {:http_request, method, {:abs_path, path}, _}} <- :gen_tcp.recv(socket, 0, 5_000) do
        length = headers(socket, 0)
        body = body(socket, length)
        {status, reply} = GenServer.call(server, {:request, method, path, body})
        respond(socket, status, reply)
      end

      :gen_tcp.close(socket)
    end

    defp headers(socket, length) do
      case :gen_tcp.recv(socket, 0, 5_000) do
        {:ok, {:http_header, _, :"Content-Length", _, value}} ->
          headers(socket, String.to_integer(value))

        {:ok, {:http_header, _, _, _, _}} ->
          headers(socket, length)

        _eoh_or_error ->
          length
      end
    end

    defp body(_socket, 0), do: nil

    defp body(socket, length) do
      :ok = :inet.setopts(socket, packet: :raw)
      {:ok, raw} = :gen_tcp.recv(socket, length, 5_000)
      Jason.decode!(raw)
    end

    defp respond(socket, status, reply) do
      :inet.setopts(socket, packet: :raw)
      body = if is_nil(reply), do: "", else: Jason.encode!(reply)

      :gen_tcp.send(socket, [
        "HTTP/1.1 #{status} X\r\ncontent-type: application/json\r\ncontent-length: ",
        Integer.to_string(byte_size(body)),
        "\r\nconnection: close\r\n\r\n",
        body
      ])
    end
  end
end
