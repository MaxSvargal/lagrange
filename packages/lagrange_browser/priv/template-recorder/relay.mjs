// The capture browser's route to `LagrangeBrowser.EgressProxy`
// (`capture-a-site-as-a-template` D2).
//
// The capture sandbox has no network interface, only loopback. Chromium is
// pointed at a listener on 127.0.0.1 here, and every connection to it is
// carried to the proxy, which is the one place a destination is checked:
//
//   * `relayToSocket(path)`: pipes each connection to the proxy's Unix
//     socket, bound into the sandbox. A Beam (bwrap) sandbox shares the host
//     kernel, so the socket is reachable as a file.
//   * `node relay.mjs stdio <port>`: carries each connection as frames over
//     stdin and stdout, to `LagrangeBrowser.EgressBridge` on the host.
//     Docker Desktop cannot pass a host Unix socket into its VM, so a Docker
//     sandbox's only channel to the host is the `docker exec -i` it runs in.
//
// A frame is `op` (1 byte), `id` (4 bytes), `length` (4 bytes) and `length`
// bytes. Ops: 0 open, 1 data, 2 close, 3 ready (sent once, when listening).
import net from 'node:net'
import { fileURLToPath } from 'node:url'

const OPEN = 0
const DATA = 1
const CLOSE = 2
const READY = 3

export function relayToSocket(path) {
  return new Promise((resolve, reject) => {
    const server = net.createServer((client) => {
      const upstream = net.connect(path)
      const end = () => {
        client.destroy()
        upstream.destroy()
      }
      client.on('error', end)
      upstream.on('error', end)
      client.pipe(upstream)
      upstream.pipe(client)
    })
    server.on('error', reject)
    // ⚠️ Unref'd: the listener must not keep node alive once the script is
    // done. Without it `capture.mjs` printed "captured" and then sat until
    // the platform's 240 s timeout killed it, on every Beam host.
    server.unref()
    server.listen(0, '127.0.0.1', () => resolve({ server, port: server.address().port }))
  })
}

// What Chromium's `--proxy-server` names for an `--egress` spec: `unix:<path>`
// starts a relay to that socket; `<host>:<port>` is a relay already running.
export async function proxyServer(spec) {
  if (spec.startsWith('unix:')) {
    const { port } = await relayToSocket(spec.slice('unix:'.length))
    return `http://127.0.0.1:${port}`
  }
  return `http://${spec}`
}

function frame(op, id, payload = Buffer.alloc(0)) {
  const head = Buffer.alloc(9)
  head.writeUInt8(op, 0)
  head.writeUInt32BE(id, 1)
  head.writeUInt32BE(payload.length, 5)
  return Buffer.concat([head, payload])
}

function relayOverStdio(port) {
  const clients = new Map()
  let next = 1

  const send = (buffer) => process.stdout.write(buffer)

  const server = net.createServer((client) => {
    const id = next++
    clients.set(id, client)
    send(frame(OPEN, id))

    client.on('data', (chunk) => {
      if (!send(frame(DATA, id, chunk))) {
        client.pause()
        process.stdout.once('drain', () => client.resume())
      }
    })
    const end = () => {
      if (clients.delete(id)) send(frame(CLOSE, id))
      client.destroy()
    }
    client.on('end', end)
    client.on('error', end)
    client.on('close', end)
  })

  let pending = Buffer.alloc(0)
  process.stdin.on('data', (chunk) => {
    pending = Buffer.concat([pending, chunk])
    while (pending.length >= 9) {
      const length = pending.readUInt32BE(5)
      if (pending.length < 9 + length) break
      const op = pending.readUInt8(0)
      const id = pending.readUInt32BE(1)
      const payload = pending.subarray(9, 9 + length)
      pending = pending.subarray(9 + length)

      const client = clients.get(id)
      if (!client) continue
      if (op === DATA) client.write(payload)
      if (op === CLOSE) {
        clients.delete(id)
        client.end()
      }
    }
  })
  // The host closed the bridge: the capture is over.
  process.stdin.on('end', () => process.exit(0))

  server.on('error', (error) => {
    process.stderr.write(`relay: ${error.message}\n`)
    process.exit(1)
  })
  server.listen(Number(port), '127.0.0.1', () => send(frame(READY, 0)))
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [mode, arg] = process.argv.slice(2)

  if (mode === 'stdio') {
    relayOverStdio(arg)
  } else if (mode === 'unix') {
    // For a grader on the host: relay to the socket, print the port.
    const { port } = await relayToSocket(arg)
    process.stdout.write(`${port}\n`)
    process.stdin.on('end', () => process.exit(0))
    process.stdin.resume()
  } else {
    process.stderr.write('usage: relay.mjs stdio <port> | relay.mjs unix <path>\n')
    process.exit(2)
  }
}
