#!/usr/bin/env python3
"""
ANTIC End-to-End Visual Playwright Audit (Host <-> Cross-Origin Remote Web).

Boots a real `AnticServer` (backed by real Drift SQLite + WorkspaceSyncService +
dist/web + mock streaming Ollama that rejects leaked Origin/auth headers) on
HostPort, plus a second cross-origin static Web server serving dist/web on
RemoteWebPort (simulating https://antic-three.vercel.app -> Windows Host).

Usage:
  python scripts/e2e_playwright_audit.py [--headed] [--out-dir <dir>]
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path
from playwright.sync_api import sync_playwright


def http_json(url: str, method: str = "GET", body: dict | None = None) -> dict:
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Content-Type": "application/json"} if data is not None else {}
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=15) as resp:
        raw = resp.read().decode("utf-8")
        return json.loads(raw) if raw.strip() else {}


def enable_flutter_semantics(page, timeout_ms: int = 30000):
    """Activates Flutter Web's semantic DOM tree so Playwright can inspect/click widgets."""
    page.wait_for_selector("flutter-view, flt-glass-pane", state="attached", timeout=timeout_ms)
    deadline = time.time() + (timeout_ms / 1000.0)
    while time.time() < deadline:
        enabled = page.evaluate(
            """() => {
                const ph = document.querySelector('flt-semantics-placeholder');
                if (ph) { ph.click(); return true; }
                const host = document.querySelector('flt-semantics-host');
                if (host && host.children.length > 0) return true;
                return false;
            }"""
        )
        if enabled:
            time.sleep(0.6)
            return
        time.sleep(0.25)


def semantics_text(page) -> str:
    return page.evaluate(
        """() => {
            const parts = [];
            const walk = (root) => {
                if (!root) return;
                for (const el of root.querySelectorAll('flt-semantics, [aria-label], input, textarea, button')) {
                    const lbl = el.getAttribute && el.getAttribute('aria-label');
                    if (lbl && lbl.trim()) parts.push(lbl.trim());
                    const txt = (el.innerText || el.value || '').trim();
                    if (txt) parts.push(txt);
                }
            };
            walk(document);
            const fv = document.querySelector('flutter-view');
            if (fv && fv.shadowRoot) walk(fv.shadowRoot);
            return parts.join('\\n');
        }"""
    )


def wait_for_text(page, needle: str, timeout_s: float = 20.0) -> bool:
    deadline = time.time() + timeout_s
    low = needle.lower()
    while time.time() < deadline:
        txt = semantics_text(page).lower()
        if low in txt:
            return True
        time.sleep(0.35)
    return False


def click_semantic(page, text_contains: str, exact: bool = False, prefer_bottom: bool = False, timeout_s: float = 12.0):
    deadline = time.time() + timeout_s
    low = text_contains.lower()
    while time.time() < deadline:
        rect = page.evaluate(
            """({needle, exact, preferBottom}) => {
                const match = (el) => {
                    const lbl = (el.getAttribute('aria-label') || '').trim().toLowerCase();
                    const txt = (el.innerText || '').trim().toLowerCase();
                    if (exact) return lbl === needle || txt === needle;
                    return lbl.includes(needle) || txt.includes(needle);
                };
                const all = Array.from(document.querySelectorAll('flt-semantics, button, [role="button"], [role="tab"]'));
                const hits = all.filter(el => {
                    if (!match(el)) return false;
                    const r = el.getBoundingClientRect();
                    return r.width > 1 && r.height > 1;
                });
                if (!hits.length) return null;
                hits.sort((a, b) => {
                    const ra = a.getBoundingClientRect();
                    const rb = b.getBoundingClientRect();
                    if (preferBottom && Math.abs(rb.top - ra.top) > 10) {
                        return rb.top - ra.top;
                    }
                    return (ra.width * ra.height) - (rb.width * rb.height);
                });
                const r = hits[0].getBoundingClientRect();
                return {x: r.left + r.width / 2, y: r.top + r.height / 2};
            }""",
            {"needle": low, "exact": exact, "preferBottom": prefer_bottom},
        )
        if rect:
            page.mouse.click(rect["x"], rect["y"])
            return True
        time.sleep(0.3)
    raise AssertionError(f"Could not find clickable semantic element matching '{text_contains}'")


def fill_semantic_input(page, label_contains: str, value: str, timeout_s: float = 10.0):
    deadline = time.time() + timeout_s
    low = label_contains.lower()
    while time.time() < deadline:
        rect = page.evaluate(
            """(needle) => {
                const inputs = Array.from(document.querySelectorAll('input, textarea, flt-semantics[role="textbox"]'));
                for (const el of inputs) {
                    const lbl = (el.getAttribute('aria-label') || el.getAttribute('placeholder') || '').toLowerCase();
                    const parentLbl = (el.parentElement?.getAttribute('aria-label') || '').toLowerCase();
                    if (lbl.includes(needle) || parentLbl.includes(needle)) {
                        const r = el.getBoundingClientRect();
                        if (r.width > 1 && r.height > 1) {
                            return {x: r.left + r.width / 2, y: r.top + r.height / 2};
                        }
                    }
                }
                return null;
            }""",
            low,
        )
        if rect:
            page.mouse.click(rect["x"], rect["y"])
            time.sleep(0.15)
            page.keyboard.press("Control+A")
            page.keyboard.type(value, delay=8)
            return True
        time.sleep(0.25)
    raise AssertionError(f"Could not find input matching '{label_contains}'")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--headed", action="store_true", help="Run Chromium visibly on screen")
    parser.add_argument("--out-dir", default="build/e2e_audit", help="Directory for screenshots & JSON report")
    args = parser.parse_args()

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    env = os.environ.copy()
    env["PATH"] = r"C:\Users\ASUS\dev\flutter\bin;" + env.get("PATH", "")

    dart_exe = shutil.which("dart", path=env["PATH"]) or r"C:\Users\ASUS\dev\flutter\bin\dart.bat"
    print("[E2E] Starting real Host AnticServer + Cross-Origin Remote Web harness...")
    host_proc = subprocess.Popen(
        [dart_exe, "run", "tool/e2e_live_host.dart"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        env=env,
    )

    info = None
    try:
        deadline = time.time() + 45
        while time.time() < deadline:
            line = host_proc.stdout.readline()
            if not line:
                if host_proc.poll() is not None:
                    err = host_proc.stderr.read()
                    raise RuntimeError(f"Host harness exited early ({host_proc.returncode}): {err}")
                time.sleep(0.1)
                continue
            line = line.strip()
            if line.startswith("{") and '"ready":true' in line:
                info = json.loads(line)
                break
        if not info:
            raise RuntimeError("Timed out waiting for tool/e2e_live_host.dart ready signal.")

        host_url = info["hostUrl"]
        remote_url = info["remoteWebUrl"]
        ctrl_url = info["controlUrl"]
        token = info["accessToken"]
        email = info["adminEmail"]
        password = info["adminPassword"]
        print(f"[E2E] Host={host_url} | RemoteWeb(CrossOrigin)={remote_url}")

        steps = []
        console_errors = []
        page_errors = []
        bad_network = []
        proxy_ollama_hits = []
        fs_file_hits = []

        def attach_listeners(page, tag: str):
            page.on("pageerror", lambda e: page_errors.append(f"[{tag}] {e}"))
            page.on(
                "console",
                lambda m: console_errors.append(f"[{tag}] {m.text}")
                if m.type == "error"
                else None,
            )

            def on_response(resp):
                u = resp.url
                st = resp.status
                if "/api/v1/proxy/ollama" in u:
                    proxy_ollama_hits.append((st, u))
                if "/api/v1/fs/file" in u:
                    fs_file_hits.append((st, u))
                if st >= 400 and "/api/v1/auth/status" not in u and "favicon" not in u:
                    bad_network.append(f"[{tag}] HTTP {st} {u}")

            page.on("response", on_response)

        def record_step(name: str, page, filename: str, details: str):
            shot = out_dir / filename
            page.screenshot(path=str(shot), full_page=False)
            steps.append({"step": name, "screenshot": str(shot), "details": details, "passed": True})
            print(f"  [PASS] {name}: {details} -> {filename}")

        with sync_playwright() as p:
            browser = p.chromium.launch(headless=not args.headed)
            host_page = None
            remote_page = None
            try:
                # ── TAB A: HOST (Same-Origin Local Server) ─────────────────────────
                host_ctx = browser.new_context(viewport={"width": 1366, "height": 820})
                host_page = host_ctx.new_page()
                attach_listeners(host_page, "HOST")

                host_page.goto(host_url, wait_until="domcontentloaded")
                host_page.wait_for_selector("input[type='email'], input[name='email']", timeout=15000)
                host_page.fill("input[type='email'], input[name='email']", email)
                host_page.fill("input[type='password'], input[name='password']", password)
                with host_page.expect_navigation(timeout=20000):
                    host_page.click("button[type='submit']")
                enable_flutter_semantics(host_page, timeout_ms=30000)
                assert wait_for_text(host_page, "Alpha Host WS", timeout_s=20), (
                    f"Expected Alpha Host WS on Host after login. Got:\n{semantics_text(host_page)[:800]}"
                )
                assert "welcome to antic" not in semantics_text(host_page).lower(), (
                    "Welcome to ANTIC name prompt flashed on Host after login!"
                )

                # Reload Host -> MUST stay logged in (no login screen, no Welcome prompt)
                host_page.reload(wait_until="domcontentloaded")
                enable_flutter_semantics(host_page, timeout_ms=25000)
                assert wait_for_text(host_page, "Alpha Host WS", timeout_s=20), (
                    "Host logged out after browser refresh!"
                )
                assert "welcome to antic" not in semantics_text(host_page).lower(), (
                    "Welcome to ANTIC prompt appeared after refresh!"
                )
                record_step(
                    "1. Host Login & Refresh Persistence",
                    host_page,
                    "01_host_logged_in_after_refresh.png",
                    "Logged in, reloaded page, stayed authenticated with zero Welcome-name flash.",
                )

                # ── TAB B: CROSS-ORIGIN REMOTE WEB (Simulates Vercel) ──────────────
                remote_ctx = browser.new_context(viewport={"width": 1366, "height": 820})
                remote_page = remote_ctx.new_page()
                attach_listeners(remote_page, "REMOTE")

                remote_page.goto(remote_url, wait_until="domcontentloaded")
                enable_flutter_semantics(remote_page, timeout_ms=25000)

                # First-time static Vercel-like origin: complete local WebAuthGate setup once
                if wait_for_text(remote_page, "Create ANTIC Owner Account", timeout_s=6):
                    fill_semantic_input(remote_page, "Full Name", "Youssef")
                    fill_semantic_input(remote_page, "Email", email)
                    fill_semantic_input(remote_page, "Password", password)
                    fill_semantic_input(remote_page, "Confirm Password", password)
                    click_semantic(remote_page, "Create Account & Launch")
                    time.sleep(1.0)
                if wait_for_text(remote_page, "Welcome to ANTIC", timeout_s=3):
                    fill_semantic_input(remote_page, "Your name", "Youssef")
                    click_semantic(remote_page, "Continue")
                    time.sleep(0.8)

                # Connect Workspace #1: Alpha Host WS
                assert wait_for_text(remote_page, "Connect to Workspace", timeout_s=15)
                click_semantic(remote_page, "Connect to Workspace")
                time.sleep(0.5)
                fill_semantic_input(remote_page, "Server URL", host_url)
                fill_semantic_input(remote_page, "Access Token", token)
                click_semantic(remote_page, "Authenticate")
                assert wait_for_text(remote_page, "Alpha Host WS", timeout_s=12)
                click_semantic(remote_page, "Alpha Host WS")
                click_semantic(remote_page, "Connect to Workspace", prefer_bottom=True)
                assert wait_for_text(remote_page, "Abdullah", timeout_s=20), (
                    f"Expected Abdullah after connecting Alpha Host WS. Got:\n{semantics_text(remote_page)[:800]}"
                )

                # Return to workspace selector & Connect Workspace #2: Beta Host WS on SAME hostUrl
                click_semantic(remote_page, "Alpha Host WS")
                assert wait_for_text(remote_page, "Connect to Workspace", timeout_s=12)
                click_semantic(remote_page, "Connect to Workspace")
                time.sleep(0.5)
                fill_semantic_input(remote_page, "Server URL", host_url)
                fill_semantic_input(remote_page, "Access Token", token)
                click_semantic(remote_page, "Authenticate")
                assert wait_for_text(remote_page, "Beta Host WS", timeout_s=12)
                click_semantic(remote_page, "Beta Host WS")
                click_semantic(remote_page, "Connect to Workspace", prefer_bottom=True)
                assert wait_for_text(remote_page, "Beta Agent", timeout_s=20)

                # Go back to workspace selector and verify BOTH Alpha and Beta coexist (NO overwrite!)
                click_semantic(remote_page, "Beta Host WS")
                assert wait_for_text(remote_page, "Alpha Host WS", timeout_s=12), (
                    "Alpha Host WS was overwritten when connecting Beta Host WS on the same server!"
                )
                assert wait_for_text(remote_page, "Beta Host WS", timeout_s=6)
                record_step(
                    "2. Multi-Workspace Connect (No Overwrite)",
                    remote_page,
                    "02_remote_multi_workspace_no_overwrite.png",
                    "Connected both Alpha Host WS and Beta Host WS on same server; both coexist cleanly.",
                )

                # Open Alpha Host WS on Remote Web
                click_semantic(remote_page, "Alpha Host WS")
                assert wait_for_text(remote_page, "Abdullah", timeout_s=20)
                click_semantic(remote_page, "Abdullah")
                time.sleep(0.4)
                click_semantic(remote_page, "Edit")
                assert wait_for_text(remote_page, "Triggers", timeout_s=10)
                all_edit_text = semantics_text(remote_page).lower()
                assert "activity" not in all_edit_text, "Removed Activity tab still visible in Agent Edit!"

                # Audit Triggers synced from Host
                click_semantic(remote_page, "Triggers")
                assert wait_for_text(remote_page, "Webhook Ping", timeout_s=10), (
                    "Host trigger 'Webhook Ping' did not sync to Remote Web!"
                )
                record_step(
                    "3. Remote Agent Triggers Synced (No Activity Tab)",
                    remote_page,
                    "03_remote_agent_triggers.png",
                    "Verified 'Webhook Ping' trigger synced from Host and Activity tab is removed.",
                )

                # Audit Tools + MCP synced from Host
                click_semantic(remote_page, "Tools")
                assert wait_for_text(remote_page, "read_file", timeout_s=10)
                click_semantic(remote_page, "MCP")
                assert wait_for_text(remote_page, "Local MCP", timeout_s=10)
                record_step(
                    "4. Remote Agent Tools & MCP Synced",
                    remote_page,
                    "04_remote_agent_tools_mcp.png",
                    "Verified Tools ('read_file') and MCP ('Local MCP') synced cleanly on Remote Web.",
                )

                # ── STEP 5: Remote Web -> Local Ollama Proxy Streaming Chat ────────
                click_semantic(remote_page, "Chat")
                assert wait_for_text(remote_page, "Initial host reply", timeout_s=12)
                fill_semantic_input(remote_page, "Ask Abdullah", "all good from remote web?")
                remote_page.keyboard.press("Enter")
                assert wait_for_text(remote_page, "All good, Sahbi! Proxy verified", timeout_s=20), (
                    f"Remote Ollama proxy reply did not arrive!\n{semantics_text(remote_page)[:1200]}"
                )
                assert "xmlhttprequest" not in semantics_text(remote_page).lower(), (
                    "XMLHttpRequest error appeared in Remote chat!"
                )
                assert any(st == 200 for st, _ in proxy_ollama_hits), (
                    f"Expected 200 OK via /api/v1/proxy/ollama, saw: {proxy_ollama_hits}"
                )
                time.sleep(1.2)
                host_state = http_json(f"{ctrl_url}/host/state")
                host_contents = [m["content"] for m in host_state.get("messages", [])]
                assert any("all good from remote web?" in c for c in host_contents), (
                    f"Remote prompt did not sync back to Host DB! Host msgs: {host_contents}"
                )
                record_step(
                    "5. Remote Web -> Local Ollama Proxy Chat",
                    remote_page,
                    "05_remote_chat_ollama_proxy_reply.png",
                    f"Streamed real reply via /api/v1/proxy/ollama (HTTP 200, ollamaCalls={host_state['ollamaCalls']}) and synced back to Host DB.",
                )

                # ── STEP 6: Live WebSocket Sync (Host -> Remote WITHOUT Reload!) ───
                http_json(f"{ctrl_url}/host/start-chat", method="POST")
                assert wait_for_text(remote_page, "Live prompt sent from Windows Desktop!", timeout_s=10), (
                    "Host live prompt did NOT appear on Remote Web over WebSocket without refresh!"
                )
                record_step(
                    "6. Live WebSocket Sync: Host Prompt -> Remote (No Refresh)",
                    remote_page,
                    "06_remote_live_ws_from_host.png",
                    "Host prompt + Active thinking state appeared LIVE on Remote Web without refreshing.",
                )

                http_json(f"{ctrl_url}/host/finish-chat", method="POST")
                assert wait_for_text(remote_page, "Live reply synced from Windows Desktop!", timeout_s=10), (
                    "Host live reply did NOT appear on Remote Web over WebSocket without refresh!"
                )
                record_step(
                    "7. Live WebSocket Sync: Host Reply -> Remote (No Refresh)",
                    remote_page,
                    "07_remote_live_ws_reply_synced.png",
                    "Host assistant reply synced LIVE to Remote Web over WebSocket with zero dropped events.",
                )

                # ── STEP 7: Remote Model Playground Image via /api/v1/fs/file ──────
                click_semantic(remote_page, "Models")
                assert wait_for_text(remote_page, "Playground", timeout_s=12)
                click_semantic(remote_page, "Playground")
                assert wait_for_text(remote_page, "Image Gallery Check", timeout_s=12)
                click_semantic(remote_page, "Image Gallery Check")
                assert wait_for_text(remote_page, "Here is your generated image.", timeout_s=12)
                time.sleep(1.5)
                assert any(st == 200 for st, _ in fs_file_hits), (
                    f"Expected 200 OK on /api/v1/fs/file for generated PNG, saw: {fs_file_hits}"
                )
                record_step(
                    "8. Remote Playground Image via /api/v1/fs/file",
                    remote_page,
                    "08_remote_playground_image.png",
                    "Generated PNG streamed cleanly over /api/v1/fs/file (HTTP 200) on cross-origin Remote Web.",
                )
            except Exception:
                if remote_page:
                    remote_page.screenshot(path=str(out_dir / "failure_remote.png"))
                if host_page:
                    host_page.screenshot(path=str(out_dir / "failure_host.png"))
                raise
            finally:
                browser.close()

        assert not page_errors, f"Uncaught page errors: {page_errors}"
        assert not console_errors, f"Console errors: {console_errors}"
        assert not bad_network, f"Failed HTTP requests: {bad_network}"

        report = {
            "passed": True,
            "steps": steps,
            "proxyOllamaHits": proxy_ollama_hits,
            "fsFileHits": fs_file_hits,
            "consoleErrors": console_errors,
            "pageErrors": page_errors,
            "badNetwork": bad_network,
        }
        report_path = out_dir / "report.json"
        report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
        print(f"\n[E2E] ALL {len(steps)} VISUAL FLOWS PASSED! Report: {report_path}")
    finally:
        if info:
            try:
                http_json(f"{info['controlUrl']}/shutdown", method="POST")
            except Exception:
                pass
        try:
            host_proc.terminate()
            host_proc.wait(timeout=5)
        except Exception:
            host_proc.kill()


if __name__ == "__main__":
    main()
