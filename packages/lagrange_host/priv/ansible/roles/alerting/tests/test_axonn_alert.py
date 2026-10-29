"""Graders for packages/lagrange_host/priv/ansible/roles/alerting/files/axonn-alert, against a local stub
standing in for Telegram and Healthchecks.io. Run: python3 -m unittest discover -s packages/lagrange_host/priv/ansible/roles/alerting/tests
"""

import json
import os
import random
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from importlib import machinery, util

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "files", "axonn-alert")
GIB = 1024**3
PRODUCT = ("..",) * 6 + ("ops", "ansible")


def load():
    loader = machinery.SourceFileLoader("axonn_alert", SCRIPT)
    spec = util.spec_from_loader("axonn_alert", loader)
    module = util.module_from_spec(spec)
    loader.exec_module(module)
    return module


alert = load()


class Stub:
    def __init__(self):
        self.requests = []
        self.reply = {"ok": True}
        stub = self

        class Handler(BaseHTTPRequestHandler):
            def handle_any(self):
                length = int(self.headers.get("Content-Length") or 0)
                body = self.rfile.read(length).decode() if length else ""
                stub.requests.append((self.command, self.path, body))
                data = json.dumps(stub.reply).encode()
                self.send_response(200)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            do_GET = do_POST = handle_any

            def log_message(self, *args):
                pass

        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        self.url = f"http://127.0.0.1:{self.server.server_port}"
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def close(self):
        self.server.shutdown()
        self.server.server_close()

    def texts(self):
        return [json.loads(b)["text"] for m, p, b in self.requests if p.endswith("/sendMessage")]

    def pings(self):
        return [p for m, p, b in self.requests if not p.endswith("/sendMessage")]


class Base(unittest.TestCase):
    def setUp(self):
        self.stub = Stub()
        self.tmp = tempfile.TemporaryDirectory()
        self.state = os.path.join(self.tmp.name, "state")
        self.env = {
            "AXONN_ALERT_ENV_FILE": os.path.join(self.tmp.name, "missing.env"),
            "AXONN_ALERT_TELEGRAM_API": self.stub.url,
            "AXONN_ALERT_TELEGRAM_TOKEN": "tok",
            "AXONN_ALERT_TELEGRAM_CHAT_ID": "-1",
            "AXONN_ALERT_PING_BASE": self.stub.url + "/ping",
            "AXONN_HEALTHCHECKS_PING_KEY": "pk",
            "AXONN_ALERT_STATE_DIR": self.state,
            "AXONN_ALERT_HOSTNAME": "axonn-test",
            "AXONN_ALERT_RETRY_DELAY": "0",
        }
        self.addCleanup(self.stub.close)
        self.addCleanup(self.tmp.cleanup)

    def config(self, **extra):
        return alert.Config({**self.env, **extra})

    def alerter(self, clock, **extra):
        return alert.Alerter(self.config(**extra), clock=clock)

    def cli(self, *args, **extra):
        env = {**os.environ, **self.env, **extra}
        return subprocess.run([sys.executable, SCRIPT, *args], env=env, capture_output=True, text=True, check=False)


class Dedup(Base):
    def test_ninety_minutes_firing_gives_one_firing_one_reminder_one_resolved(self):
        clock = [1000.0]
        a = self.alerter(lambda: clock[0])
        for minute in range(90):
            clock[0] = 1000.0 + minute * 60
            a.observe("unit-failed:axonn.service", True, "critical", "axonn.service has failed", "journalctl -u axonn.service")
        clock[0] += 60
        a.observe("unit-failed:axonn.service", False, "critical", "axonn.service has failed", "journalctl -u axonn.service")
        texts = self.stub.texts()
        self.assertEqual(3, len(texts), texts)
        self.assertIn("journalctl -u axonn.service", texts[0])
        self.assertIn("still firing after 1h 0m", texts[1])
        self.assertIn("resolved after 1h 30m", texts[2])

    def test_a_message_count_stays_within_the_bound_for_any_sequence(self):
        rng = random.Random(7)
        for _ in range(60):
            sent = []
            clock = [0.0]
            a = self.alerter(lambda: clock[0])
            a.deliver = lambda text, sent=sent: sent.append(text) or True
            a.store.directory = tempfile.mkdtemp(dir=self.tmp.name)
            flips, previous = 0, False
            steps = rng.randint(20, 240)
            for step in range(steps):
                clock[0] = step * 60.0
                active = rng.random() < 0.7
                flips += active != previous
                previous = active
                a.observe("k", active, "critical", "text", "cmd")
            self.assertLessEqual(len(sent), flips + 1 + steps // 60 + 1, sent)

    def test_fifteen_keys_in_one_minute_send_ten_and_one_fold(self):
        a = self.alerter(lambda: 5000.0)
        for n in range(15):
            a.observe(f"k{n}", True, "critical", f"row {n}", "cmd")
        a.flush()
        texts = self.stub.texts()
        self.assertEqual(11, len(texts))
        self.assertIn("5 more alerts held back", texts[-1])


class Ping(Base):
    def run_ping(self, result):
        self.stub.requests.clear()
        done = self.cli("ping", "axonn-drift", result)
        self.assertEqual(0, done.returncode, done.stderr)
        return self.stub.pings()

    def test_success_pings_the_slug(self):
        self.assertEqual(["/ping/pk/axonn-drift"], self.run_ping("success"))

    def test_exit_code_and_timeout_ping_fail(self):
        self.assertEqual(["/ping/pk/axonn-drift/fail"], self.run_ping("exit-code"))
        self.assertEqual(["/ping/pk/axonn-drift/fail"], self.run_ping("timeout"))

    def test_a_missing_key_logs_once_and_exits_zero(self):
        env = {"AXONN_HEALTHCHECKS_PING_KEY": ""}
        first = self.cli("ping", "axonn-drift", "success", **env)
        second = self.cli("ping", "axonn-drift", "success", **env)
        self.assertEqual((0, 0), (first.returncode, second.returncode))
        self.assertIn("no Healthchecks.io ping key", first.stderr)
        self.assertNotIn("no Healthchecks.io ping key", second.stderr)
        self.assertEqual([], self.stub.requests)

    def test_the_service_result_is_the_default(self):
        done = self.cli("ping", "axonn-drift", SERVICE_RESULT="exit-code")
        self.assertEqual(0, done.returncode)
        self.assertEqual(["/ping/pk/axonn-drift/fail"], self.stub.pings())


class FakeHost(alert.Host):
    def __init__(self, config):
        super().__init__(config)
        self.units = {}
        self.healthy = True
        self.disks = []
        self.pressure = None
        self.marker = None
        self.logs = {}
        self.launch = None

    def sandbox_launch(self):
        return self.launch

    def unit(self, name):
        return self.units.get(name)

    def health(self):
        return self.healthy

    def filesystems(self):
        return self.disks

    def memory_full_avg60(self):
        return self.pressure

    def marker_age(self, now):
        return self.marker

    def journal(self, args, since):
        return self.logs.get(" ".join(args), [])


class Check(Base):
    def setUp(self):
        super().setUp()
        self.clock = [100000.0]
        self.cfg = self.config(AXONN_ALERT_WATCHED_UNITS="axonn.service postgresql@16-platform.service", AXONN_ALERT_PHX_HOST="axonn.test")
        self.host = FakeHost(self.cfg)
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])

    def tick(self, times=1):
        for _ in range(times):
            alert.check_rows(self.cfg, self.host, self.alerter, {"last_check": self.clock[0] - 60})
            self.clock[0] += 60

    def test_a_restart_loop_alerts_once_while_a_single_old_restart_does_not(self):
        self.host.units = {"axonn.service": {"state": "active", "restarts": 0}}
        self.tick()
        for count in (1, 2, 3):
            self.host.units["axonn.service"]["restarts"] = count
            self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("[critical]", texts[0])
        self.assertIn("axonn.service restarted 3 times", texts[0])

    def test_a_unit_that_restarted_an_hour_ago_does_not_alert(self):
        self.host.units = {"axonn.service": {"state": "active", "restarts": 5}}
        self.tick(120)
        self.assertEqual([], self.stub.texts())

    def test_a_failed_database_unit_alerts_with_its_inspect_command_and_no_log_line(self):
        self.host.units = {"postgresql@16-platform.service": {"state": "failed", "restarts": 0}}
        self.host.logs["-u postgresql@16-platform.service"] = ["FATAL: secret tenant row"]
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts))
        self.assertIn("journalctl -u postgresql@16-platform.service", texts[0])
        self.assertNotIn("secret", texts[0])

    def test_a_deploy_marker_silences_health_for_ten_minutes_then_it_alerts(self):
        self.host.healthy = False
        self.host.marker = 120.0
        self.tick(5)
        self.assertEqual([], self.stub.texts())
        self.host.marker = 11 * 60.0
        self.tick(3)
        texts = self.stub.texts()
        self.assertEqual(1, len(texts))
        self.assertIn("health request fails", texts[0])

    def test_a_failed_sandbox_launch_alerts_once_through_a_deploy_and_resolves_once(self):
        self.host.marker = 30.0
        self.host.launch = "never"
        self.tick(4)
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("[critical]", texts[0])
        self.assertIn("never", texts[0])
        self.assertIn("journalctl -u axonn-probe@a", texts[0])
        self.host.marker = None
        self.host.launch = "ok"
        self.tick(4)
        texts = self.stub.texts()
        self.assertEqual(2, len(texts), texts)
        self.assertIn("resolved", texts[1])

    def test_an_unknown_launch_state_neither_fires_nor_resolves(self):
        self.host.launch = "unknown"
        self.tick(3)
        self.assertEqual([], self.stub.texts())
        self.host.launch = "stopped abc 2026-10-20T08:00:00Z"
        self.tick()
        self.host.launch = "unknown"
        self.tick(3)
        self.assertEqual(1, len(self.stub.texts()))

    def disk(self, pct):
        return [{"label": "/", "pct": pct, "free": 100 * GIB, "inode_pct": 10.0}]

    def test_a_filling_disk_warns_then_goes_critical_then_stays_quiet(self):
        series = [80, 86, 86, 93] + [93] * 20
        for pct in series:
            self.host.disks = self.disk(pct)
            self.tick()
        texts = self.stub.texts()
        self.assertEqual(2, len(texts), texts)
        self.assertIn("[warning]", texts[0])
        self.assertIn("escalated", texts[1])
        self.assertIn("[critical]", texts[1])

    def test_a_filesystem_at_the_threshold_does_not_flap_and_resolves_below_82(self):
        for pct in [80, 86, 86, 93]:
            self.host.disks = self.disk(pct)
            self.tick()
        self.stub.requests.clear()
        for step in range(60):
            self.host.disks = self.disk(84 if step % 2 else 86)
            self.tick()
        self.assertEqual([], self.stub.texts())
        self.host.disks = self.disk(81)
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts))
        self.assertIn("resolved", texts[0])

    def test_memory_pressure_needs_five_checks(self):
        self.host.pressure = 12.0
        self.tick(4)
        self.assertEqual([], self.stub.texts())
        self.tick()
        self.assertEqual(1, len(self.stub.texts()))

    def test_a_kernel_oom_kill_alerts_without_the_log_line(self):
        self.host.logs["-k"] = ["Out of memory: Killed process 4242 (beam.smp) total-vm:1kB"]
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts))
        self.assertNotIn("beam.smp", texts[0])


class Heartbeat(Base):
    def run_heartbeat(self, reply):
        self.stub.reply = reply
        return self.cli("heartbeat")

    def test_a_refused_message_reports_nothing(self):
        done = self.run_heartbeat({"ok": False})
        self.assertEqual(1, done.returncode)
        self.assertEqual([], self.stub.pings())

    def test_an_accepted_message_pings_the_heartbeat_check(self):
        done = self.run_heartbeat({"ok": True})
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertEqual(["/ping/pk/axonn-heartbeat"], self.stub.pings())


class RealHost(Base):
    def script(self, name, body):
        path = os.path.join(self.tmp.name, name)
        with open(path, "w") as handle:
            handle.write("#!/bin/sh\n" + body)
        os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)
        return path

    def test_dry_run_lists_every_watched_unit_through_fake_commands_and_exits_zero(self):
        systemctl = self.script("systemctl", "printf 'ActiveState=active\\nNRestarts=0\\n'\n")
        journalctl = self.script("journalctl", "exit 0\n")
        curl = self.script("curl", "exit 0\n")
        done = self.cli(
            "check",
            "--dry-run",
            AXONN_ALERT_SYSTEMCTL=systemctl,
            AXONN_ALERT_JOURNALCTL=journalctl,
            AXONN_ALERT_CURL=curl,
            AXONN_ALERT_WATCHED_UNITS="axonn.service caddy.service pgbouncer.service",
            AXONN_ALERT_WATCHED_PATHS=self.tmp.name,
            AXONN_ALERT_PHX_HOST="axonn.test",
        )
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertIn("axonn.service caddy.service pgbouncer.service", done.stdout)
        self.assertEqual([], self.stub.requests)

    def test_a_failed_unit_through_the_real_host_sends_one_alert(self):
        systemctl = self.script("systemctl", "printf 'ActiveState=failed\\nNRestarts=0\\n'\n")
        journalctl = self.script("journalctl", "exit 0\n")
        done = self.cli("check", AXONN_ALERT_SYSTEMCTL=systemctl, AXONN_ALERT_JOURNALCTL=journalctl, AXONN_ALERT_WATCHED_UNITS="caddy.service")
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertEqual(1, len(self.stub.texts()))
        self.assertIn("/ping/pk/host-minute", self.stub.pings())


class RoleTemplates(unittest.TestCase):
    def read(self, *parts):
        with open(os.path.join(HERE, "..", *parts), encoding="utf-8") as handle:
            return handle.read()

    def test_the_ping_drop_in_runs_as_root_so_it_can_read_the_env_file(self):
        self.assertIn("ExecStopPost=+", self.read("templates", "50-alert-ping.conf.j2"))

    def test_the_healthchecks_upsert_is_keyed_on_the_check_name(self):
        self.assertIn("unique: [name]", self.read("tasks", "healthchecks.yml"))

    def test_the_platform_env_carries_the_operator_chat_id_from_the_escrow_secret(self):
        template = self.read(*PRODUCT, "templates", "axonn.env.j2")
        loaded = self.read(*PRODUCT, "inventory", "group_vars", "all", "product.yml")
        self.assertIn("AXONN_OPERATOR_TELEGRAM_CHAT_ID={{ axonn_secret_values.AXONN_ALERT_TELEGRAM_CHAT_ID }}", template)
        self.assertIn("AXONN_ALERT_TELEGRAM_CHAT_ID]", loaded)



class DeployMarker(unittest.TestCase):
    def test_any_products_marker_counts(self):
        mod = load()
        with tempfile.TemporaryDirectory() as root:
            os.makedirs(os.path.join(root, "shop"))
            path = os.path.join(root, "shop", "active")
            open(path, "w").close()
            os.utime(path, (1000, 1000))
            host = mod.Host(mod.Config({"AXONN_ALERT_DEPLOY_MARKER": os.path.join(root, "active")}))
            self.assertEqual(host.marker_age(1060), 60)
            os.remove(path)
            self.assertIsNone(host.marker_age(1060))


if __name__ == "__main__":
    unittest.main()
