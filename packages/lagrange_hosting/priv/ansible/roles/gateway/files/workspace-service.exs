# sandbox/FR-1559: the workspace service on SOCKET for the workspaces under TENANTS_ROOT,
# from the beams in ./ebin beside this file.
Code.prepend_path(Path.join(__DIR__, "ebin"))
[socket, tenants_root] = System.argv()

{:ok, _service} =
  Lagrange.Storage.Backend.Service.start_link(socket: socket, tenants_root: tenants_root)

Process.sleep(:infinity)
