"""Drive actual Jenkins input steps over loopback inside an offline container."""

import base64
import http.cookiejar
import json
from pathlib import Path
import re
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.request import build_opener, HTTPCookieProcessor, Request

BASE = "http://127.0.0.1:8080/"
CLIENT = build_opener(HTTPCookieProcessor(http.cookiejar.CookieJar()))
HEADERS = {}
WORK = Path("/tmp/worker/workspace/review")


def request(path, post=False):
    req = Request(BASE + path, b"" if post else None, HEADERS)
    with CLIENT.open(req, timeout=12) as response:
        return response.read()


def wait_for(check, what, seconds=150):
    for _ in range(seconds):
        try:
            value = check()
            if value:
                return value
        except HTTPError as exc:
            if exc.code not in (404, 503):
                raise
        except URLError:
            pass
        time.sleep(1)
    raise TimeoutError(what)


def start_agent():
    password = Path("/tmp/test-auth")
    wait_for(lambda: password.exists() and password.stat().st_size, "controller boot")
    token = base64.b64encode(("reviewer09:" + password.read_text()).encode())
    HEADERS["Authorization"] = "Basic " + token.decode()
    crumb = json.loads(wait_for(lambda: request("crumbIssuer/api/json"), "crumb"))
    HEADERS[crumb["crumbRequestField"]] = crumb["crumb"]
    Path("/tmp/agent.jar").write_bytes(request("jnlpJars/agent.jar"))
    Path("/tmp/worker").mkdir(exist_ok=True)
    subprocess.Popen(["java", "-jar", "/tmp/agent.jar", "-url", BASE,
                      "-name", "worker", "-secret", "@/tmp/worker-key",
                      "-webSocket", "-workDir", "/tmp/worker"], stdout=subprocess.DEVNULL)
    wait_for(lambda: not json.loads(request("computer/worker/api/json"))["offline"],
             "agent connection", 60)
    print("PASS separate agent online, controller executors=0")


def run(number, mode, expected):
    path = f"job/review/{number}/"
    request("job/review/build?delay=0sec", True)

    def status():
        return json.loads(request(path + "api/json"))["result"]

    def console():
        return request(path + "consoleText").decode()

    def gate():
        log = console()
        return "Input requested" in log or "Record locally" in log or status()

    try:
        wait_for(gate, "build never reached approval")
        if status():
            raise RuntimeError("build ended before approval")
        log = console()
        assert "REVIEW commit=" + sys.argv[1] in log and "APPLY local receipt" not in log
        digest = re.search(r"PLAN sha256=([a-f0-9]{64})", log).group(1)
        saved = WORK / "receipt/.private/review.tfplan"
        assert saved.is_file() and saved.stat().st_mode & 0o077 == 0
        if mode == "tamper":
            with saved.open("ab") as stream:
                stream.write(b"changed after review")
        action = "abort" if mode == "reject" else "proceedEmpty"
        request(path + "input/Review09/" + action, True)
        result = wait_for(status, "job did not finish")
        log = console()
        assert result == expected, result
        assert "PASS workspace cleared" in log and not saved.exists()
        assert ("APPLY local receipt" in log) == (mode == "approve")
        if mode != "reject":
            assert "APPROVED by=reviewer09 sha256=" + digest in log
        if mode == "tamper":
            assert "BLOCKED plan digest mismatch" in log
        if mode == "approve":
            assert "PASS receipt matches mock plan" in log
            assert "PASS local state empty" in log
        for line in log.splitlines():
            if line.startswith(("[Pipeline] { (", "REVIEW ", "PLAN ", "APPROVED ", "BLOCKED ", "PASS ", "APPLY ")):
                print(line)
        print(f"PASS Jenkins #{number} {mode} => {result}")
    except Exception:
        for line in console().splitlines()[-65:]:
            if not any(s in line.lower() for s in ("secret", "password", "credential", "token")):
                print(line[:250])
        raise


start_agent()
run(1, "reject", "ABORTED")
run(2, "tamper", "FAILURE")
run(3, "approve", "SUCCESS")
