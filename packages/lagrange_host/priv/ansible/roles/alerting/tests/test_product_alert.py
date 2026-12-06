"""Graders for packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert, against a local stub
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
SCRIPT = os.path.join(HERE, "..", "files", "product-alert")
GIB = 1024**3


def load():
    loader = machinery.SourceFileLoader("lagrange_alert", SCRIPT)
    spec = util.spec_from_loader("lagrange_alert", loader)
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
            "LAGRANGE_ALERT_ENV_FILE": os.path.join(self.tmp.name, "missing.env"),
            "LAGRANGE_ALERT_TELEGRAM_API": self.stub.url,
            "LAGRANGE_ALERT_TELEGRAM_TOKEN": "tok",
            "LAGRANGE_ALERT_TELEGRAM_CHAT_ID": "-1",
            "LAGRANGE_ALERT_PING_BASE": self.stub.url + "/ping",
            "LAGRANGE_HEALTHCHECKS_PING_KEY": "pk",
            "LAGRANGE_ALERT_STATE_DIR": self.state,
            "LAGRANGE_ALERT_HOSTNAME": "product-test",
            "LAGRANGE_ALERT_RETRY_DELAY": "0",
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
            a.observe("unit-failed:product.service", True, "critical", "product.service has failed", "journalctl -u product.service")
        clock[0] += 60
        a.observe("unit-failed:product.service", False, "critical", "product.service has failed", "journalctl -u product.service")
        texts = self.stub.texts()
        self.assertEqual(3, len(texts), texts)
        self.assertIn("journalctl -u product.service", texts[0])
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
        done = self.cli("ping", "product-drift", result)
        self.assertEqual(0, done.returncode, done.stderr)
        return self.stub.pings()

    def test_success_pings_the_slug(self):
        self.assertEqual(["/ping/pk/product-drift"], self.run_ping("success"))

    def test_exit_code_and_timeout_ping_fail(self):
        self.assertEqual(["/ping/pk/product-drift/fail"], self.run_ping("exit-code"))
        self.assertEqual(["/ping/pk/product-drift/fail"], self.run_ping("timeout"))

    def test_a_missing_key_logs_once_and_exits_zero(self):
        env = {"LAGRANGE_HEALTHCHECKS_PING_KEY": ""}
        first = self.cli("ping", "product-drift", "success", **env)
        second = self.cli("ping", "product-drift", "success", **env)
        self.assertEqual((0, 0), (first.returncode, second.returncode))
        self.assertIn("no Healthchecks.io ping key", first.stderr)
        self.assertNotIn("no Healthchecks.io ping key", second.stderr)
        self.assertEqual([], self.stub.requests)

    def test_the_service_result_is_the_default(self):
        done = self.cli("ping", "product-drift", SERVICE_RESULT="exit-code")
        self.assertEqual(0, done.returncode)
        self.assertEqual(["/ping/pk/product-drift/fail"], self.stub.pings())


class FakeHost(alert.Host):
    def __init__(self, config):
        super().__init__(config)
        self.units = {}
        self.healthy = True
        self.disks = []
        self.fds = []
        self.pressure = None
        self.marker = None
        self.logs = {}
        self.launch = None
        self.queue = None

    def mail_queue(self):
        return self.queue

    def sandbox_launch(self):
        return self.launch

    def unit(self, name):
        return self.units.get(name)

    def health(self):
        return self.healthy

    def filesystems(self):
        return self.disks

    def descriptors(self, now):
        return self.fds

    def memory_full_avg60(self):
        return self.pressure

    def marker_age(self, now):
        return self.marker

    def journal(self, args, since):
        return self.logs.get(" ".join(args), [])


class Checking(Base):
    def setUp(self):
        super().setUp()
        self.clock = [100000.0]
        self.cfg = self.config(LAGRANGE_ALERT_WATCHED_UNITS="product.service postgresql@16-platform.service", LAGRANGE_ALERT_PHX_HOST="product.test")
        self.host = FakeHost(self.cfg)
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])

    def tick(self, times=1):
        for _ in range(times):
            alert.check_rows(self.cfg, self.host, self.alerter, {"last_check": self.clock[0] - 60})
            self.clock[0] += 60


class Check(Checking):
    def test_a_restart_loop_alerts_once_while_a_single_old_restart_does_not(self):
        self.host.units = {"product.service": {"state": "active", "restarts": 0}}
        self.tick()
        for count in (1, 2, 3):
            self.host.units["product.service"]["restarts"] = count
            self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("[critical]", texts[0])
        self.assertIn("product.service restarted 3 times", texts[0])

    def test_a_unit_that_restarted_an_hour_ago_does_not_alert(self):
        self.host.units = {"product.service": {"state": "active", "restarts": 5}}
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
        self.assertIn("journalctl -u product-probe@a", texts[0])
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

    def gateway(self, open_):
        return [{"unit": "ex-sandbox-gateway.service", "pid": 4242, "open": open_, "limit": 1000}]

    def test_a_leaking_gateway_warns_at_half_its_limit_then_goes_critical_then_resolves(self):
        for open_ in [400, 500, 500, 600, 800, 800, 900]:
            self.host.fds = self.gateway(open_)
            self.tick()
        texts = self.stub.texts()
        self.assertEqual(2, len(texts), texts)
        self.assertIn("[warning]", texts[0])
        self.assertIn("ex-sandbox-gateway.service holds 500 of its 1000 descriptors", texts[0])
        self.assertIn("sudo product-descriptors", texts[0])
        self.assertIn("[critical]", texts[1])
        self.assertIn("escalated", texts[1])
        self.host.fds = self.gateway(100)
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(3, len(texts), texts)
        self.assertIn("resolved", texts[2])

    def test_a_release_slot_at_85_percent_of_its_limit_goes_critical(self):
        slot = [{"unit": "shop@a.service", "pid": 5151, "open": 55706, "limit": 65536}]
        for _ in range(2):
            self.host.fds = slot
            self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("[critical]", texts[0])
        self.assertIn("shop@a.service holds 55706 of its 65536 descriptors", texts[0])

    def test_a_gateway_below_half_its_limit_never_alerts(self):
        for open_ in [100, 490, 499, 300] * 5:
            self.host.fds = self.gateway(open_)
            self.tick()
        self.assertEqual([], self.stub.texts())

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
        self.assertEqual(["/ping/pk/product-heartbeat"], self.stub.pings())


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
            LAGRANGE_ALERT_SYSTEMCTL=systemctl,
            LAGRANGE_ALERT_JOURNALCTL=journalctl,
            LAGRANGE_ALERT_CURL=curl,
            LAGRANGE_ALERT_WATCHED_UNITS="product.service caddy.service pgbouncer.service",
            LAGRANGE_ALERT_WATCHED_PATHS=self.tmp.name,
            LAGRANGE_ALERT_PHX_HOST="product.test",
        )
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertIn("product.service caddy.service pgbouncer.service", done.stdout)
        self.assertEqual([], self.stub.requests)

    def test_a_failed_unit_through_the_real_host_sends_one_alert(self):
        systemctl = self.script("systemctl", "printf 'ActiveState=failed\\nNRestarts=0\\n'\n")
        journalctl = self.script("journalctl", "exit 0\n")
        done = self.cli("check", LAGRANGE_ALERT_SYSTEMCTL=systemctl, LAGRANGE_ALERT_JOURNALCTL=journalctl, LAGRANGE_ALERT_WATCHED_UNITS="caddy.service")
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertEqual(1, len(self.stub.texts()))
        self.assertIn("/ping/pk/host-minute", self.stub.pings())


class DeployDegraded(Checking):
    def setUp(self):
        super().setUp()
        self.log = os.path.join(self.tmp.name, "deploys.log")
        self.cfg = self.config(LAGRANGE_ALERT_DEPLOY_LOG=self.log)
        self.host = FakeHost(self.cfg)
        self.host.launch = "ok"
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])

    def row(self, sha, outcome, end="2026-11-05T09:12:00Z"):
        with open(self.log, "a", encoding="utf-8") as handle:
            handle.write(f"{sha} deploy 2026-11-05T09:10:00Z {end} {outcome}\n")

    def test_s1_a_switch_step_that_failed_its_probe_fires_naming_the_sha_and_its_unit(self):
        self.row("abc1234", "ok", end="2026-11-04T08:00:00Z")
        self.row("gateway-1f2e3d4", "degraded")
        self.tick(3)
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("gateway-1f2e3d4", texts[0])
        self.assertIn("2026-11-05T09:12:00Z", texts[0])
        self.assertIn("journalctl -u ex-sandbox-gateway.service", texts[0])

    def test_s2_a_cutover_with_no_launch_fires_naming_the_sha_and_the_probe_unit(self):
        self.row("abc1234", "degraded")
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("abc1234", texts[0])
        self.assertIn("journalctl -u product-probe@a -u product-probe@b", texts[0])

    def test_s3_a_later_good_row_resolves_it(self):
        self.row("abc1234", "degraded")
        self.tick()
        self.row("def5678", "ok")
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(2, len(texts), texts)
        self.assertIn("resolved", texts[1])

    def test_s4_no_degraded_row_fires_nothing(self):
        for outcome in ("ok", "failed", "gateway"):
            self.row("abc1234", outcome)
            self.tick()
        self.assertEqual([], self.stub.texts())

    def test_s4_a_missing_or_empty_log_fires_nothing(self):
        self.tick()
        open(self.log, "w").close()
        self.tick()
        self.assertEqual([], self.stub.texts())


class RoleTemplates(unittest.TestCase):
    def read(self, *parts):
        with open(os.path.join(HERE, "..", *parts), encoding="utf-8") as handle:
            return handle.read()

    def test_the_ping_drop_in_runs_as_root_so_it_can_read_the_env_file(self):
        self.assertIn("ExecStopPost=+", self.read("templates", "50-alert-ping.conf.j2"))

    def test_the_descriptor_record_is_written_as_root_and_its_failure_does_not_stop_the_check(self):
        self.assertIn("ExecStartPre=-+/usr/local/bin/{{ lagrange_product }}-descriptors record {{ lagrange_alert_state_dir }}/descriptors.json", self.read("templates", "product-watch.service.j2"))

    def test_the_healthchecks_upsert_is_keyed_on_the_check_name(self):
        self.assertIn("unique: [name]", self.read("tasks", "healthchecks.yml"))



class DescriptorRecord(unittest.TestCase):
    def test_a_fresh_descriptor_record_is_read_and_a_stale_or_missing_one_is_not(self):
        with tempfile.TemporaryDirectory() as state:
            host = alert.Host(alert.Config({"LAGRANGE_ALERT_STATE_DIR": state}))
            self.assertEqual([], host.descriptors(1000))
            path = os.path.join(state, "descriptors.json")
            rows = [{"unit": "ex-sandbox-gateway.service", "pid": 7, "open": 12, "limit": 65536}]
            with open(path, "w") as handle:
                json.dump(rows, handle)
            os.utime(path, (1000, 1000))
            self.assertEqual(rows, host.descriptors(1060))
            self.assertEqual([], host.descriptors(1000 + 181))


class MailCheck(Base):
    """deployment/FR-364/S3: a stopped relay, then mail deferred past the age."""

    def setUp(self):
        super().setUp()
        self.clock = [100000.0]
        self.cfg = self.config(
            LAGRANGE_ALERT_WATCHED_UNITS="postfix.service opendkim.service",
            LAGRANGE_ALERT_MAIL_UNITS="postfix.service opendkim.service",
            LAGRANGE_ALERT_MAIL_DEFERRED_AGE="3600",
        )
        self.host = FakeHost(self.cfg)
        self.host.units = {"postfix.service": {"state": "active", "restarts": 0}, "opendkim.service": {"state": "active", "restarts": 0}}
        self.host.queue = []
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])

    def tick(self):
        alert.check_rows(self.cfg, self.host, self.alerter, {"last_check": self.clock[0] - 60})
        self.clock[0] += 60

    def deferred(self, age, *addresses):
        return {"queue_name": "deferred", "arrival_time": self.clock[0] - age, "recipients": [{"address": a} for a in addresses]}

    def test_a_stopped_relay_alerts_naming_it_and_resolves_when_it_runs(self):
        self.host.units["postfix.service"]["state"] = "inactive"
        self.tick()
        self.host.units["postfix.service"]["state"] = "active"
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(2, len(texts), texts)
        self.assertIn("[critical]", texts[0])
        self.assertIn("postfix.service", texts[0])
        self.assertIn("resolved", texts[1])

    def test_a_failed_relay_alerts_once_through_the_watched_units(self):
        self.host.units["postfix.service"]["state"] = "failed"
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("postfix.service has failed", texts[0])

    def test_old_deferred_mail_alerts_by_domain_and_count_with_no_address(self):
        self.host.queue = [
            self.deferred(3700, "alice@unreachable.test", "bob@unreachable.test"),
            self.deferred(4000, "carol@unreachable.test"),
            self.deferred(3700, "dave@other.test"),
            self.deferred(60, "erin@fresh.test"),
            {"queue_name": "active", "arrival_time": 0, "recipients": [{"address": "frank@active.test"}]},
        ]
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("unreachable.test: 2", texts[0])
        self.assertIn("other.test: 1", texts[0])
        for absent in ("fresh.test", "active.test", "alice", "bob", "carol", "dave", "@"):
            self.assertNotIn(absent, texts[0])
        self.host.queue = []
        self.tick()
        self.assertIn("resolved", self.stub.texts()[-1])

    def test_a_refused_smarthost_login_is_named_by_relay_and_never_by_login(self):
        self.cfg = self.config(
            LAGRANGE_ALERT_MAIL_UNITS="",
            LAGRANGE_ALERT_MAIL_DEFERRED_AGE="3600",
            LAGRANGE_ALERT_MAIL_SMARTHOST="smtp.relay.test",
        )
        self.host = FakeHost(self.cfg)
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])
        refused = self.deferred(3700, "alice@unreachable.test")
        refused["recipients"][0]["delay_reason"] = "SASL authentication failed; server smtp.relay.test said: 535 apikey-login rejected"
        self.host.queue = [refused, self.deferred(3700, "dave@other.test")]
        self.tick()
        texts = self.stub.texts()
        self.assertEqual(1, len(texts), texts)
        self.assertIn("smarthost login refused by smtp.relay.test", texts[0])
        self.assertIn("unreachable.test: 1", texts[0])
        for absent in ("apikey", "535", "alice"):
            self.assertNotIn(absent, texts[0])
        self.host.queue = []
        self.tick()
        self.assertIn("resolved", self.stub.texts()[-1])

    def test_a_plain_deferral_does_not_claim_a_refused_login(self):
        self.cfg = self.config(LAGRANGE_ALERT_MAIL_UNITS="", LAGRANGE_ALERT_MAIL_DEFERRED_AGE="3600", LAGRANGE_ALERT_MAIL_SMARTHOST="smtp.relay.test")
        self.host = FakeHost(self.cfg)
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])
        self.host.queue = [self.deferred(3700, "alice@unreachable.test")]
        self.tick()
        self.assertNotIn("login refused", self.stub.texts()[0])

    def test_fresh_deferred_mail_does_not_alert(self):
        self.host.queue = [self.deferred(3500, "alice@unreachable.test")]
        self.tick()
        self.assertEqual([], self.stub.texts())

    def test_no_age_means_no_queue_check(self):
        self.cfg = self.config(LAGRANGE_ALERT_MAIL_UNITS="", LAGRANGE_ALERT_MAIL_DEFERRED_AGE="")
        self.host = FakeHost(self.cfg)
        self.host.queue = [self.deferred(99999, "alice@unreachable.test")]
        self.alerter = alert.Alerter(self.cfg, clock=lambda: self.clock[0])
        self.tick()
        self.assertEqual([], self.stub.texts())


class DeployMarker(unittest.TestCase):
    def test_any_products_marker_counts(self):
        mod = load()
        with tempfile.TemporaryDirectory() as root:
            os.makedirs(os.path.join(root, "shop-deploy", "shop"))
            path = os.path.join(root, "shop-deploy", "shop", "active")
            open(path, "w").close()
            os.utime(path, (1000, 1000))
            host = mod.Host(mod.Config({"LAGRANGE_ALERT_DEPLOY_MARKER": os.path.join(root, "demo-deploy", "active")}))
            self.assertEqual(host.marker_age(1060), 60)
            os.remove(path)
            self.assertIsNone(host.marker_age(1060))


if __name__ == "__main__":
    unittest.main()
