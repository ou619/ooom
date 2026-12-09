#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
supervisor.py -- 钛合金桥接 SV 层看门狗（supervisor）

条款映射（架构书 v1.1 §4.2）：
  SV-C01  每 20 秒一轮，对每个受管端口发一次 JSON-RPC initialize；
          连续 3 次失败才动作，日志写 FAIL n/3 与 RESTART。
  SV-C02  端口归属只用 Get-NetTCPConnection -LocalPort <n> 的 OwningProcess 判定；
          该进程 ExecutablePath 必须以 pythonw.exe 结尾，且 CommandLine 必须含
          pc_bridge_lite.py；任一不符写 FOREIGN_OCCUPANT 且**不杀**；
          18830 列入 never_restart_ports，永不参与重启。
  SV-C03  同一端口按日志时间戳的 10 分钟滚动窗口计数，最多 5 次 RESTART；
          第 6 次写 CRITICAL COOLDOWN 并停该端口 10 分钟（不按日期字符串计数）。
  SV-C04  日志 supervisor-YYYYMMDD.log；单行 "ISO8601 LEVEL EVENT key=value"；
          保留 14 天自动删。
  SV-C05  每轮最后写一行 ALIVE pid=<pid> ts=<iso>，供外部按"末行距今 < 40 秒"判活。
  SV-C06  只观测 sshd 与 CloudflaredTunnel（任务 + 进程），写 SSHD_DOWN / CF_DOWN；
          本文件不含任何启动服务的路径，绝不自己拉起二者。
  并发安全  每个端口一把进程内锁，同一端口同一时刻只允许一个重启动作。

运行方式（由 Bridge-Supervisor 计划任务以 SYSTEM 拉起）：
  pythonw.exe C:\\Users\\ouzhi\\_fw\\bridge\\supervisor.py
调试/演练（只观测，不杀不起）：
  pythonw.exe supervisor.py --observe-only --rounds 4
"""

import argparse
import base64
import ctypes
import datetime
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request

VERSION = "1.0.0"
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CONFIG = os.path.join(SCRIPT_DIR, "supervisor.json")
MUTEX_NAME = "Global\\TitaniumBridgeSupervisorSV"
CREATE_NO_WINDOW = 0x08000000
PROCESS_TERMINATE = 0x0001

# 允许把 401/406 当成"活着"的端口码（与 health.ps1 实测判据一致：/mcp 无令牌恒 401）
DEFAULT_ALIVE_CODES = [401, 406]


# --------------------------------------------------------------------------- 时间/格式

def now_local():
    return datetime.datetime.now()


def iso(dt=None):
    """ISO8601 本地时间，显式拼时区偏移（Windows 上 datetime.strftime('%z') 返回空串）。"""
    dt = dt or now_local()
    try:
        off = datetime.datetime.now().astimezone().utcoffset() or datetime.timedelta(0)
    except Exception:
        off = datetime.timedelta(0)
    total = int(off.total_seconds())
    sign = "+" if total >= 0 else "-"
    total = abs(total)
    return dt.strftime("%Y-%m-%dT%H:%M:%S") + "%s%02d:%02d" % (sign, total // 3600, (total % 3600) // 60)


def parse_ts(text):
    """解析日志行前 19 个字符（ISO8601 本地时间，不依赖时区串）。"""
    try:
        return datetime.datetime.strptime(text[:19], "%Y-%m-%dT%H:%M:%S")
    except Exception:
        return None


_KV_BAD = re.compile(r"[\s]+")


def kv_clean(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    s = "" if value is None else str(value)
    s = s.replace("\r", " ").replace("\n", " ").strip()
    s = _KV_BAD.sub("_", s)
    return s if s else "-"


# --------------------------------------------------------------------------- 日志

class Log(object):
    """SV-C04：supervisor-YYYYMMDD.log，行格式 ISO8601 LEVEL EVENT key=value，保留 N 天。"""

    NAME_RE = None

    def __init__(self, cfg):
        self.dir = cfg["dir"]
        self.prefix = cfg["prefix"]
        self.retention_days = int(cfg["retention_days"])
        self.lock = threading.Lock()
        self._last_prune = 0.0
        try:
            if not os.path.isdir(self.dir):
                os.makedirs(self.dir)
        except Exception:
            pass
        self.NAME_RE = re.compile(r"^%s-(\d{8})\.log$" % re.escape(self.prefix))
        self.prune()

    def path_for(self, dt=None):
        dt = dt or now_local()
        return os.path.join(self.dir, "%s-%s.log" % (self.prefix, dt.strftime("%Y%m%d")))

    def write(self, level, event, **kv):
        ts = iso()
        parts = [ts, level, event]
        for key in kv:
            parts.append("%s=%s" % (key, kv_clean(kv[key])))
        line = " ".join(parts)
        with self.lock:
            try:
                with open(self.path_for(), "a", encoding="utf-8", newline="\n") as fh:
                    fh.write(line + "\n")
                    fh.flush()
            except Exception:
                pass
        return line

    def files(self, since_days=None):
        out = []
        try:
            names = os.listdir(self.dir)
        except Exception:
            return out
        today = now_local()
        for name in names:
            m = self.NAME_RE.match(name)
            if not m:
                continue
            try:
                day = datetime.datetime.strptime(m.group(1), "%Y%m%d")
            except Exception:
                continue
            if since_days is not None and (today - day).days > since_days:
                continue
            out.append((day, os.path.join(self.dir, name)))
        out.sort()
        return out

    def prune(self):
        """删掉 retention_days 天之前的日志文件。"""
        cutoff = now_local() - datetime.timedelta(days=self.retention_days)
        removed = []
        for day, path in self.files():
            if day < cutoff:
                try:
                    os.remove(path)
                    removed.append(os.path.basename(path))
                except Exception:
                    pass
        self._last_prune = time.time()
        return removed

    def prune_maybe(self, every_seconds=3600):
        if time.time() - self._last_prune >= every_seconds:
            return self.prune()
        return []

    def read_events(self, since, event_names=None, port=None):
        """按行时间戳读事件：返回 [(datetime, event, dict(kv))]，只取 since 之后的。"""
        wanted = set(event_names) if event_names else None
        out = []
        for day, path in self.files(since_days=2):
            try:
                with open(path, "r", encoding="utf-8", errors="replace") as fh:
                    for raw in fh:
                        line = raw.rstrip("\r\n")
                        if len(line) < 24:
                            continue
                        ts = parse_ts(line)
                        if ts is None or ts < since:
                            continue
                        bits = line.split(" ")
                        if len(bits) < 3:
                            continue
                        ev = bits[2]
                        if wanted is not None and ev not in wanted:
                            continue
                        fields = {}
                        for token in bits[3:]:
                            if "=" in token:
                                k, v = token.split("=", 1)
                                fields[k] = v
                        if port is not None and fields.get("port") != str(port):
                            continue
                        out.append((ts, ev, fields))
            except Exception:
                continue
        out.sort(key=lambda item: item[0])
        return out


# --------------------------------------------------------------------------- 令牌

class TokenSource(object):
    """令牌来源由 supervisor.json 指定；本文件不写任何明文令牌，日志里也不落值。

    当前实现：从既有 run_all.ps1 的 $pool 里按端口读（只认变量/字段名，不抄值）。
    """

    def __init__(self, cfg, log):
        self.cfg = cfg or {}
        self.log = log
        self.cache = {}
        self.loaded_at = None

    def _from_ps1_pool(self):
        path = self.cfg.get("path")
        pattern = self.cfg.get("regex")
        if not path or not pattern:
            return {}
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except Exception:
            return {}
        found = {}
        try:
            for m in re.finditer(pattern, text):
                found[str(m.group(1))] = m.group(2)
        except Exception:
            return {}
        return found

    def token_for(self, port):
        if not self.cache or self.loaded_at is None or (time.time() - self.loaded_at) > 300:
            self.cache = self._from_ps1_pool()
            self.loaded_at = time.time()
        return self.cache.get(str(port))

    def describe(self):
        return "%s:%s" % (self.cfg.get("type", "none"), self.cfg.get("path", "-"))


# --------------------------------------------------------------------------- 探测 / 归属

def b64_ps(script):
    return base64.b64encode(script.encode("utf-16-le")).decode()


def run_ps(script, timeout=15):
    """跑一段 PowerShell，返回 (rc, stdout, stderr)。用 -EncodedCommand 避开引号问题。"""
    prog = os.path.join(os.environ.get("SystemRoot", r"C:\Windows"),
                        "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
    pre = "$ProgressPreference='SilentlyContinue';$ErrorActionPreference='Continue';"
    try:
        cp = subprocess.run([prog, "-NoProfile", "-NonInteractive",
                             "-EncodedCommand", b64_ps(pre + script)],
                            capture_output=True, timeout=timeout, creationflags=CREATE_NO_WINDOW)
        out = (cp.stdout or b"").decode("utf-8", "replace")
        err = (cp.stderr or b"").decode("utf-8", "replace")
        return cp.returncode, out, err
    except Exception as exc:
        return -1, "", repr(exc)


def clean_ps_out(text):
    keep = []
    for line in (text or "").splitlines():
        if line.startswith("#< CLIXML") or line.startswith("<Objs"):
            continue
        keep.append(line)
    return "\n".join(keep).strip()


OWNER_QUERY = r"""
$c = Get-NetTCPConnection -LocalPort __PORT__ -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $c) { 'NOLISTEN'; exit 0 }
$pid_ = $c.OwningProcess
$pr = Get-CimInstance Win32_Process -Filter "ProcessId=$pid_" -ErrorAction SilentlyContinue
if (-not $pr) { 'PIDGONE pid=' + $pid_; exit 0 }
'RUNNING pid=' + $pr.ProcessId + ' exe=' + $pr.ExecutablePath + ' cmd=' + $pr.CommandLine
"""


def query_owner(port, timeout=15):
    """SV-C02：端口归属只认 socket 的 OwningProcess，不从命令行推断端口。"""
    rc, out, err = run_ps(OWNER_QUERY.replace("__PORT__", str(int(port))), timeout)
    text = clean_ps_out(out)
    if rc != 0 or not text:
        return {"state": "error", "raw": (text or clean_ps_out(err))[:400]}
    first = text.splitlines()[0]
    if first.startswith("NOLISTEN"):
        return {"state": "nolisten"}
    if first.startswith("PIDGONE"):
        return {"state": "pidgone", "pid": first.split("pid=")[-1].strip()}
    if first.startswith("RUNNING"):
        info = {"state": "running", "pid": "", "exe": "", "cmd": ""}
        m = re.search(r"pid=(\d+)", first)
        if m:
            info["pid"] = m.group(1)
        m = re.search(r"exe=(.*?)(?: cmd=|$)", first)
        if m:
            info["exe"] = m.group(1).strip()
        m = re.search(r"cmd=(.*)$", first)
        if m:
            info["cmd"] = m.group(1).strip()
        return info
    return {"state": "error", "raw": first[:400]}


def probe_port(port, token, pcfg, timeout):
    """发一次 JSON-RPC initialize。返回 (code, err)。code=0 表示连不上/超时。"""
    path = pcfg.get("path", "/mcp")
    body = json.dumps(pcfg.get("body") or {
        "jsonrpc": "2.0", "id": 1, "method": "initialize",
        "params": {"protocolVersion": "2024-11-05", "capabilities": {},
                   "clientInfo": {"name": "supervisor", "version": VERSION}},
    }).encode()
    headers = {"Content-Type": "application/json",
               "Accept": "application/json, text/event-stream"}
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request("http://127.0.0.1:%d%s" % (int(port), path),
                                 data=body, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            resp.read(64)
            return int(resp.status), ""
    except urllib.error.HTTPError as exc:
        try:
            exc.read(64)
        except Exception:
            pass
        return int(exc.code), ""
    except Exception as exc:
        return 0, type(exc).__name__


def kill_pid(pid):
    """只用于杀掉 SV-C02 判定为"自己人"的 pythonw 实例。"""
    try:
        k32 = ctypes.windll.kernel32
        handle = k32.OpenProcess(PROCESS_TERMINATE, False, int(pid))
        if not handle:
            return False
        ok = k32.TerminateProcess(handle, 1)
        k32.CloseHandle(handle)
        return bool(ok)
    except Exception:
        return False

# --------------------------------------------------------------------------- 观测外部（只读）

EXT_QUERY = r"""
$s = Get-Service -Name '__SSHD__' -ErrorAction SilentlyContinue
if ($s) { 'SSHD state=' + $s.Status } else { 'SSHD state=absent' }
$t = Get-ScheduledTask -TaskName '__TASK__' -ErrorAction SilentlyContinue
if ($t) {
    $i = Get-ScheduledTaskInfo -TaskName '__TASK__' -ErrorAction SilentlyContinue
    'CF task=' + $t.State + ' rc=' + $i.LastTaskResult
} else { 'CF task=absent' }
$p = @(Get-CimInstance Win32_Process -Filter "Name='__PROC__'" -ErrorAction SilentlyContinue)
'CF proc=' + $p.Count
"""


class Supervisor(object):
    def __init__(self, cfg, log, observe_only=False):
        self.cfg = cfg
        self.log = log
        self.observe_only = bool(observe_only or cfg.get("runtime", {}).get("dry_run", False))
        self.ports = cfg["ports"]
        self.poll = cfg["poll"]
        self.restart_cfg = cfg["restart"]
        self.probe_cfg = cfg.get("probe", {})
        self.ok_codes = set(self.probe_cfg.get("ok_codes", [200]))
        self.alive_codes = set(self.probe_cfg.get("alive_codes", DEFAULT_ALIVE_CODES))
        self.auth_as_failure = bool(self.probe_cfg.get("auth_codes_as_failure", False))
        self.safety = cfg.get("safety", {})
        self.never_restart = set(int(p) for p in self.safety.get("never_restart_ports", []))
        self.launcher = cfg.get("launcher", {})
        self.owner_cfg = cfg.get("ownership", {})
        self.tokens = TokenSource(cfg.get("token_source", {}), log)
        self.locks = {}
        self.fails = {}
        self.cooldown_until = {}
        self.mode = "observe" if self.observe_only else "live"
        for item in self.ports:
            port = int(item["port"])
            self.locks[port] = threading.Lock()
            self.fails[port] = 0
            self.cooldown_until[port] = None
        self._ext_state = {}
        self._ext_last = 0.0
        self._ext_busy = False
        self._round_no = 0
        self._recover_cooldowns()

    # -- 恢复现场：日志里还没结束的冷却 --------------------------------
    def _recover_cooldowns(self):
        since = now_local() - datetime.timedelta(minutes=int(self.restart_cfg["cooldown_minutes"]))
        events = self.log.read_events(since, ("COOLDOWN",))
        for ts, _ev, fields in events:
            try:
                port = int(fields.get("port"))
                until = parse_ts(fields.get("until", ""))
            except Exception:
                continue
            if until and until > now_local():
                self.cooldown_until[port] = until

    # -- SV-C03：滚动窗口计数（按行时间戳，不按日期字符串） ---------------
    def restarts_in_window(self, port):
        minutes = int(self.restart_cfg["window_minutes"])
        since = now_local() - datetime.timedelta(minutes=minutes)
        return self.log.read_events(since, ("RESTART",), port=port)

    # -- 归属白名单 ---------------------------------------------------
    def is_ours(self, info):
        exe = (info.get("exe") or "").strip().strip('"').lower()
        cmd = (info.get("cmd") or "").lower()
        exe_ok = exe.endswith(self.owner_cfg.get("exe_suffix", "pythonw.exe").lower())
        cmd_ok = self.owner_cfg.get("cmd_marker", "pc_bridge_lite.py").lower() in cmd
        return exe_ok and cmd_ok

    # -- 重启动作 -----------------------------------------------------
    def launch_instances(self):
        program = self.launcher.get("program", "powershell.exe")
        script = self.launcher.get("script", "")
        args = list(self.launcher.get("args", [])) + [script]
        try:
            subprocess.Popen([program] + args,
                             stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL,
                             creationflags=CREATE_NO_WINDOW,
                             close_fds=True)
            return True
        except Exception:
            return False

    def try_restart(self, item):
        port = int(item["port"])
        if port in self.never_restart:
            self.log.write("INFO", "SKIP_OBSERVE", port=port, reason="never_restart_ports")
            return
        now = now_local()
        until = self.cooldown_until.get(port)
        if until and now < until:
            self.log.write("WARN", "COOLDOWN_ACTIVE", port=port, until=iso(until))
            return
        window = self.restarts_in_window(port)
        if len(window) >= int(self.restart_cfg["max_restarts"]):
            until = now + datetime.timedelta(minutes=int(self.restart_cfg["cooldown_minutes"]))
            self.cooldown_until[port] = until
            self.log.write("CRITICAL", "COOLDOWN", port=port,
                           restarts_in_window=len(window), window_min=int(self.restart_cfg["window_minutes"]),
                           until=iso(until), note="stop_restarts_for_cooldown")
            return

        own = query_owner(port)
        state = own.get("state")
        if state == "running" and not self.is_ours(own):
            self.log.write("WARN", "FOREIGN_OCCUPANT", port=port, pid=own.get("pid", "?"),
                           exe=own.get("exe", "?") or "?", action="none")
            return
        if state == "error":
            self.log.write("WARN", "OWNERSHIP_UNKNOWN", port=port, action="none",
                           raw=own.get("raw", "?")[:200])
            return

        action_no = len(window) + 1
        self.log.write("WARN", "RESTART", port=port, attempt="%d/%d" % (action_no, int(self.restart_cfg["max_restarts"])),
                       reason="probe_fail", owner_pid=own.get("pid", "-"))
        if self.observe_only:
            self.log.write("INFO", "WOULD_RESTART", port=port, reason="observe_only",
                           would_kill=own.get("pid", "-"))
            self.fails[port] = 0
            return

        if state == "running":
            ok = kill_pid(own.get("pid"))
            self.log.write("INFO", "KILLED", port=port, pid=own.get("pid"), ok=ok)
            time.sleep(float(self.restart_cfg.get("kill_settle_seconds", 1.5)))
        launched = self.launch_instances()
        self.log.write("INFO", "LAUNCH", port=port, ok=launched,
                       program=self.launcher.get("program", "?"))
        time.sleep(float(self.restart_cfg.get("post_restart_wait_seconds", 10)))
        token = self.tokens.token_for(port)
        code, err = probe_port(port, token, self.probe_cfg,
                               float(self.poll.get("probe_timeout_seconds", 5)))
        self.log.write("INFO", "RESTART_RESULT", port=port, http=code,
                       ok=(code in self.ok_codes), err=err or "-")
        self.fails[port] = 0

    # -- SV-C01：单端口一轮 --------------------------------------------
    def check_port(self, item):
        port = int(item["port"])
        role = item.get("role", "supervised")
        timeout = float(self.poll.get("probe_timeout_seconds", 5))
        token = self.tokens.token_for(port)
        with self.locks[port]:
            started = time.time()
            code, err = probe_port(port, token, self.probe_cfg, timeout)
            took_ms = int((time.time() - started) * 1000)
            if code in self.ok_codes:
                self.fails[port] = 0
                self.log.write("INFO", "PING", port=port, ok="true", http=code,
                               took_ms=took_ms, role=role)
                return
            if code in self.alive_codes and not self.auth_as_failure:
                self.fails[port] = 0
                self.log.write("INFO", "PING", port=port, ok="auth", http=code,
                               took_ms=took_ms, role=role, note="alive_but_auth_rejected")
                return
            self.fails[port] += 1
            threshold = int(self.poll["fail_threshold"])
            self.log.write("WARN", "FAIL", n="%d/%d" % (self.fails[port], threshold),
                           port=port, http=code, err=err or "-", role=role)
            if self.fails[port] >= threshold:
                self.try_restart(item)

    # -- SV-C06：只观测 sshd 与 CloudflaredTunnel（一次 PowerShell 调用取三项事实）----
    def check_external(self):
        ext = self.cfg.get("external", {})
        every = int(ext.get("check_every_rounds", 3))
        if every > 1 and (self._round_no % every) != 0:
            return
        if self._ext_busy:
            return
        self._ext_busy = True
        try:
            cf = ext.get("cloudflared", {})
            script = (EXT_QUERY
                      .replace("__SSHD__", ext.get("sshd", {}).get("service", "sshd"))
                      .replace("__TASK__", cf.get("task", "CloudflaredTunnel"))
                      .replace("__PROC__", cf.get("process", "cloudflared.exe")))
            _rc, out, _err = run_ps(script, 20)
            text = clean_ps_out(out)
            sshd_state = "unknown"
            task_state = "unknown"
            proc_count = 0
            match = re.search(r"SSHD state=(\S+)", text)
            if match:
                sshd_state = match.group(1)
            match = re.search(r"CF task=(\S+)", text)
            if match:
                task_state = match.group(1)
            match = re.search(r"CF proc=(\d+)", text)
            if match:
                proc_count = int(match.group(1))
            reassert = float(ext.get("reassert_seconds", 900))
            now = time.time()
            forced = (now - self._ext_last) >= reassert
            self._emit_transition("SSHD", sshd_state == "running", forced,
                                  state=sshd_state, action="none")
            self._emit_transition("CF", (task_state == "Running") or (proc_count > 0), forced,
                                  task_state=task_state, proc=proc_count, action="none")
            self._ext_last = now
        finally:
            self._ext_busy = False

    def _emit_transition(self, tag, ok, forced, **kv):
        prev = self._ext_state.get(tag)
        if ok == prev and not forced:
            return
        self._ext_state[tag] = ok
        if ok:
            self.log.write("INFO", tag + "_OK", **kv)
        else:
            self.log.write("WARN", tag + "_DOWN", **kv)

    # -- 一轮 ---------------------------------------------------------
    def run_round(self):
        self._round_no += 1
        for item in self.ports:
            try:
                self.check_port(item)
            except Exception as exc:
                self.log.write("ERROR", "PORT_LOOP_EXC", port=item.get("port"), err=repr(exc)[:200])
        try:
            self.check_external()
        except Exception as exc:
            self.log.write("ERROR", "EXTERNAL_EXC", err=repr(exc)[:200])
        pending = ",".join(str(p) for p, n in self.fails.items() if n) or "-"
        # SV-C05：每轮最后一行必须是心跳，且不含任何端口号（避免污染 PING 间隔判据）
        self.log.write("INFO", "ALIVE", pid=os.getpid(), ts=iso(),
                       round=self._round_no, mode=self.mode,
                       supervised=len([p for p in self.ports if p.get("role", "supervised") == "supervised"]),
                       observing=len([p for p in self.ports if p.get("role") != "supervised"]),
                       fails=pending)

    def run(self, max_rounds=0):
        """固定节拍：每轮按绝对时刻排下一次，保证 PING 间隔稳定在 interval（SV-C01 的 18-22s）。"""
        interval = float(self.poll["interval_seconds"])
        next_at = time.time()
        while True:
            self.run_round()
            if max_rounds and self._round_no >= max_rounds:
                self.log.write("INFO", "STOP", pid=os.getpid(), rounds=self._round_no, reason="max_rounds")
                return 0
            next_at += interval
            now = time.time()
            if next_at < now - (interval / 2.0):
                next_at = now + interval   # 落后超过半拍就重新对齐，不做追赶式连发
            time.sleep(max(0.2, next_at - now))


# --------------------------------------------------------------------------- 单实例互斥

def acquire_mutex():
    """同一台机只允许一个 supervisor 存在（SV-C07 的唯一性要求落到运行时）。"""
    try:
        k32 = ctypes.windll.kernel32
        handle = k32.CreateMutexW(None, False, MUTEX_NAME)
        if not handle:
            return (None, True)
        already = (k32.GetLastError() == 183)  # ERROR_ALREADY_EXISTS
        return (handle, already)
    except Exception:
        return (None, True)


# --------------------------------------------------------------------------- main

def load_config(path):
    # utf-8-sig：Windows PowerShell 5.1 的 Set-Content -Encoding UTF8 / 记事本会写 BOM，
    # 用 utf-8 打开会直接 JSONDecodeError（实测，2026-12-09）。
    with open(path, "r", encoding="utf-8-sig") as fh:
        return json.load(fh)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Titanium Bridge supervisor (SV layer)")
    ap.add_argument("--config", default=DEFAULT_CONFIG)
    ap.add_argument("--observe-only", action="store_true", help="只记日志不动手（演练用）")
    ap.add_argument("--rounds", type=int, default=0, help="跑 N 轮后退出（0=常驻）")
    ap.add_argument("--interval", type=float, default=0, help="覆盖 poll.interval_seconds")
    ap.add_argument("--log-dir", default="", help="覆盖 log.dir")
    args = ap.parse_args(argv)

    cfg = load_config(args.config)
    if args.log_dir:
        cfg["log"]["dir"] = args.log_dir
    if args.interval:
        cfg["poll"]["interval_seconds"] = args.interval

    log = Log(cfg["log"])
    handle, already = acquire_mutex()
    if already:
        log.write("CRITICAL", "DUPLICATE_SUPERVISOR", pid=os.getpid(), action="exit",
                  mutex=MUTEX_NAME)
        return 3

    sup = Supervisor(cfg, log, observe_only=args.observe_only)
    log.write("INFO", "SUPERVISOR_START", pid=os.getpid(), version=VERSION, mode=sup.mode,
              interval=int(cfg["poll"]["interval_seconds"]),
              threshold=int(cfg["poll"]["fail_threshold"]),
              supervised=len([p for p in sup.ports if p.get("role", "supervised") == "supervised"]),
              never_restart=",".join(str(p) for p in sorted(sup.never_restart)),
              token_source=sup.tokens.describe(), config=os.path.basename(args.config))
    try:
        return sup.run(args.rounds)
    except KeyboardInterrupt:
        log.write("INFO", "STOP", pid=os.getpid(), reason="keyboard_interrupt")
        return 0
    except Exception as exc:
        log.write("CRITICAL", "FATAL", pid=os.getpid(), err=repr(exc)[:300])
        return 1


if __name__ == "__main__":
    sys.exit(main())
