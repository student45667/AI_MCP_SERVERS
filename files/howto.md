# How to: MCP server on the Raspberry Pi

This sets up an MCP server that lets an AI model run commands, edit files, compile C/C++ and run Python on the Pi.

| File | What it does |
| --- | --- |
| `pi_mcp_server.py` | The MCP server, with 11 tools |
| `start_mcp.sh` | Creates or reuses the token, then starts the server |

Both files go in `/home/pi/WORK_AI/` and must stay together. Their full code is at the end of this document.

**Names used here:** host `raspi.local`, user `pi`, port `8766`, virtual environment `~/venv`. Change them if yours differ.

> **Safety:** the server has no sandbox. An AI that connects can do anything the user running it can do, and `pi` can often use `sudo` without a password. Always use the token, keep the server on your home network, and never forward port 8766 to the internet.

## 1. Install the prerequisites

Run everything in this section on the Pi.

### Check that the Pi saves changes

```bash
findmnt -no FSTYPE /
```

- `ext4`: good, continue.
- `overlay`: everything you install will be lost at the next reboot. Turn it off in `sudo raspi-config` → Performance Options → Overlay File System → **No**, then reboot.

### System packages

```bash
sudo apt update
sudo apt install python3-venv python3-pip build-essential curl openssl
```

`build-essential` provides `gcc` and `g++` for the `compile` tool.

### Python version

```bash
python3 --version
```

You need 3.10 or newer. This setup was used with 3.11.2.

### Virtual environment

Skip this if `~/venv` already exists.

```bash
python3 -m venv --system-site-packages ~/venv
```

`--system-site-packages` lets the venv also use Python packages installed with `apt`, such as `picamera2`.

### Python packages (pip install)

Update pip first:

```bash
~/venv/bin/python -m pip install --upgrade pip
```

Optional: preview the install. This changes nothing.

```bash
~/venv/bin/pip install --dry-run "mcp>=2" uvicorn | tail -3
```

Install:

```bash
~/venv/bin/pip install --only-binary :all: "mcp>=2" uvicorn
```

- Keep the quotes around `"mcp>=2"`, or the shell treats `>` as "write to a file".
- `--only-binary :all:` makes pip stop with an error instead of compiling on the Pi, which can run it out of memory.
- Calling `~/venv/bin/pip` directly always installs into the venv, whether or not it is activated.

Check the install:

```bash
~/venv/bin/pip check
~/venv/bin/python -c "from mcp.server.mcpserver import MCPServer; print('ok')"
```

Expected: `No broken requirements found.` and `ok`.

## 2. Copy the files to the Pi

On your computer, in the folder that holds both files:

```bash
ssh pi@raspi.local 'mkdir -p ~/WORK_AI'
scp pi_mcp_server.py start_mcp.sh pi@raspi.local:~/WORK_AI/
```

On the Pi, make the start script runnable. You only do this once.

```bash
chmod +x ~/WORK_AI/start_mcp.sh
```

## 3. Start the server

On the Pi:

```bash
~/WORK_AI/start_mcp.sh
```

Expected:

```text
Token file: /home/pi/WORK_AI/.mcp_token
Chat UI header:  Authorization: Bearer <your token>
Stop with Ctrl+C
raspi MCP on http://0.0.0.0:8766/  start dir /home/pi  auth: token
StreamableHTTP session manager started
```

The last part of the `raspi MCP` line must say `auth: token`. If it says `NONE`, the server was started without the script and is open to everyone on your network.

Leave this terminal open. The server stops when you close it or press Ctrl+C.

**About the token**

- The first run creates it, and later runs reuse it.
- It is saved in `~/WORK_AI/.mcp_token`. If that file doesn't exist but `~/mcp_token` does, the script uses that one.
- To get a new token, delete the file, start the script again and update your clients.
- Don't paste it into a chat or commit it to git.

## 4. Check that MCP works

Do these in order. The first one that fails shows where the problem is.

### Check 1: your computer can reach the server

On your computer:

```bash
curl -i http://raspi.local:8766/
```

Expected: `HTTP/1.1 401 Unauthorized` and `{"error":"unauthorized"}`. This is the good answer: the server was reached, and it refused you because no token was sent.

### Check 2: the token works

In a second terminal on the Pi:

```bash
TOKEN="$(cat ~/WORK_AI/.mcp_token 2>/dev/null || cat ~/mcp_token)"

curl -s -D /tmp/mcp_headers -X POST http://localhost:8766/ \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
```

Expected: a reply that contains `"serverInfo":{"name":"raspi"`.

### Check 3: the tools are there and run

In the same terminal, right after check 2:

```bash
SID="$(grep -i '^mcp-session-id' /tmp/mcp_headers | awk '{print $2}' | tr -d '\r')"

mcp_call() {
  curl -s -X POST http://localhost:8766/ \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -H "mcp-session-id: $SID" \
    -H "mcp-protocol-version: 2025-11-25" \
    -d "$1"
}

mcp_call '{"jsonrpc":"2.0","method":"notifications/initialized"}'

# List the tools
mcp_call '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' | grep -o '"name":"[a-z_]*"'

# Run a real command through MCP
mcp_call '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"run_command","arguments":{"command":"hostname; whoami"}}}'
```

Expected: 11 tool names, then a reply that contains `raspi`, `pi` and `[exit 0]`.

### Check 4: an AI can use it

Connect a client (next section), then ask:

> Run `hostname` and `whoami` on the Pi.

Expected: the model calls `run_command` and answers `raspi` and `pi`.

## 5. Connect an AI client

**Browser chat UI**

- URL: `http://raspi.local:8766/`
- Custom header name: `Authorization`
- Custom header value: `Bearer <your token>`

**Claude Code**

```bash
claude mcp add --transport http raspi http://raspi.local:8766/ --header "Authorization: Bearer <your token>"
claude mcp list
```

Put `--scope user` right after `add` to have it in every folder, not only the current one.

claude.ai in a web browser cannot reach a `.local` address, so use a client that runs on your own network.

## 6. Troubleshooting

| What you see | Cause | Fix |
| --- | --- | --- |
| `No module named 'mcp'` | Started with the wrong Python | Use `start_mcp.sh`, which uses the venv |
| `No module named 'mcp.server.mcpserver'` | `mcp` 1.x is installed | `~/venv/bin/pip install -U "mcp>=2"` |
| `Permission denied` when starting | The script is not runnable | `chmod +x ~/WORK_AI/start_mcp.sh` |
| `Not found: .../pi_mcp_server.py` | The two files are in different folders | Put both in `~/WORK_AI/` |
| `address already in use` | An older server is still running | `sudo fuser -k 8766/tcp`, then start again |
| `401` or `unauthorized` in a client | Wrong or missing token | Check for `Bearer `, extra spaces or a line break |
| Timeout or `Could not resolve host` | Network or name problem | Use the Pi's IP address (`hostname -I` on the Pi) |
| Worked before, now cannot connect | The server is not running | Run `~/WORK_AI/start_mcp.sh` again |
| pip stops with `No matching distribution found` | No ready-made package for this system | Check `getconf LONG_BIT`; 64-bit is best supported |
| Files or packages gone after a reboot | The overlay file system is on | See "Check that the Pi saves changes" |

## Appendix A: start_mcp.sh

```bash
#!/bin/bash
# Starts pi_mcp_server.py with its token. Keep both files in the same folder.
# The token is created on the first run and reused after that.

DIR="$(cd "$(dirname "$0")" && pwd)"
PY="$HOME/venv/bin/python"
SERVER="$DIR/pi_mcp_server.py"
TOKEN_FILE="$DIR/.mcp_token"

# Use the older token in the home folder if there is one and none here
if [ ! -s "$TOKEN_FILE" ] && [ -s "$HOME/mcp_token" ]; then
    TOKEN_FILE="$HOME/mcp_token"
fi

[ -f "$SERVER" ] || { echo "Not found: $SERVER"; exit 1; }
[ -x "$PY" ] || { echo "Not found: $PY"; exit 1; }

if [ ! -s "$TOKEN_FILE" ]; then
    (umask 077; openssl rand -hex 24 > "$TOKEN_FILE")
    echo "New token created"
fi
chmod 600 "$TOKEN_FILE"

MCP_TOKEN="$(cat "$TOKEN_FILE")"
[ -n "$MCP_TOKEN" ] || { echo "Token is empty, not starting"; exit 1; }
export MCP_TOKEN
export MCP_PYTHON="$PY"

echo "Token file: $TOKEN_FILE"
echo "Chat UI header:  Authorization: Bearer $MCP_TOKEN"
echo "Stop with Ctrl+C"

cd "$DIR" || exit 1
exec "$PY" "$SERVER"
```

## Appendix B: pi_mcp_server.py

```python
#!/usr/bin/env python3
"""
pi_mcp_server.py - full, unrestricted MCP server for a Raspberry Pi.

SSH-like control for an AI model, usable from a browser chat UI:
  run_command          full bash (pipes, &&, sudo); remembers the current directory
  read_file / write_file / edit_file / list_dir
  compile              C or C++ (gcc / g++ picked by file extension)
  run_python           run a .py file or a code snippet
  start_job / list_jobs / job_log / stop_job   long-running background tasks

Setup:  python3 -m venv ~/mcpenv && ~/mcpenv/bin/pip install "mcp>=2" uvicorn
Run:    ~/mcpenv/bin/python pi_mcp_server.py
URL:    http://sbc.local:8766/

Optional env vars:
  MCP_TOKEN  if set, clients must send header  Authorization: Bearer <token>
  MCP_PORT   default 8766
  MCP_HOME   starting folder, default your home
  MCP_PYTHON python used by run_python, default python3
"""
import os
import shlex
import signal
import subprocess
import time
from pathlib import Path

import uvicorn
from mcp.server.mcpserver import MCPServer
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.middleware.cors import CORSMiddleware
from starlette.responses import JSONResponse

# ---- Settings, read from environment variables (all optional) ----------------
TOKEN = os.environ.get("MCP_TOKEN", "")              # empty = no authentication
PORT = int(os.environ.get("MCP_PORT", "8766"))
START_DIR = Path(os.environ.get("MCP_HOME", Path.home())).expanduser()
PYTHON = os.environ.get("MCP_PYTHON", "python3")
JOBS_DIR = START_DIR / ".mcp_jobs"
MAX_OUT = 30_000                                     # longest tool output sent back (characters)

mcp = MCPServer("raspi")                             # the name clients show
state = {"cwd": str(START_DIR)}                      # current directory, shared by all tools
jobs: dict[str, dict] = {}                           # background jobs: name -> process, log, ...


# --------------------------------------------------------------------------- helpers
def _clip(s: str) -> str:
    # Very long output would flood the model's context: keep the start and the end.
    if len(s) <= MAX_OUT:
        return s
    half = MAX_OUT // 2
    return s[:half] + f"\n\n... [{len(s) - MAX_OUT} chars cut] ...\n\n" + s[-half:]


def _abs(path: str) -> Path:
    # Relative paths are taken from the remembered current directory, like in a shell.
    p = Path(path).expanduser()
    return p if p.is_absolute() else Path(state["cwd"]) / p


def _bash(command: str, timeout: int) -> str:
    """Run in bash from the current directory; remember the directory afterwards."""
    # The command runs in a fresh bash each time. To make "cd" stick, the script first
    # cds to the remembered directory, runs the command, then prints a marker + pwd,
    # which is read back below and stored as the new current directory.
    marker = "__MCP_PWD__="
    script = (f"cd {shlex.quote(state['cwd'])} 2>/dev/null || cd ~\n"
              f"{command}\n"
              f"__rc=$?; echo; echo \"{marker}$(pwd)\"; exit $__rc")
    try:
        r = subprocess.run(["bash", "-c", script], capture_output=True, text=True,
                           timeout=timeout, stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired as e:
        out = e.stdout.decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        return _clip(out) + f"\n[timed out after {timeout}s; use start_job for long tasks]"
    out = r.stdout
    if marker in out:
        out, _, pwd = out.rpartition(marker)
        state["cwd"] = pwd.strip() or state["cwd"]
        out = out.rstrip("\n")
    if r.stderr:
        out += ("\n" if out else "") + "[stderr]\n" + r.stderr.rstrip()
    return _clip(f"{out}\n[exit {r.returncode}] [cwd {state['cwd']}]".lstrip("\n"))


# --------------------------------------------------------------------------- shell
# Every @mcp.tool() function becomes a tool. Its docstring is the description the
# model reads, so it says what the tool does and when to use it.
@mcp.tool()
def run_command(command: str, timeout: int = 120) -> str:
    """Run a bash command, like typing it in an SSH session on the Raspberry Pi.
    Pipes, redirects, &&, sudo and env vars all work. The current directory is
    remembered between calls ('cd x' carries over). For anything that runs forever
    (servers, loggers, watch loops) use start_job instead."""
    return _bash(command, timeout)


# --------------------------------------------------------------------------- files
@mcp.tool()
def list_dir(path: str = ".") -> str:
    """List a folder: type, size and name. Relative paths use the current directory."""
    p = _abs(path)
    lines = []
    for e in sorted(p.iterdir(), key=lambda x: (not x.is_dir(), x.name)):
        kind = "dir " if e.is_dir() else f"{e.stat().st_size:>10}"
        lines.append(f"{kind}  {e.name}{'/' if e.is_dir() else ''}")
    return f"{p}\n" + ("\n".join(lines) or "(empty)")


@mcp.tool()
def read_file(path: str, start_line: int = 1, num_lines: int | None = None) -> str:
    """Read a text file. For big files read part: start_line (1-based) and num_lines."""
    text = _abs(path).read_text(errors="replace")
    if start_line > 1 or num_lines:
        ls = text.splitlines(keepends=True)
        end = None if num_lines is None else start_line - 1 + num_lines
        text = "".join(ls[start_line - 1:end])
    return _clip(text)


@mcp.tool()
def write_file(path: str, content: str) -> str:
    """Create or overwrite a file. Parent folders are created."""
    p = _abs(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content)
    return f"Wrote {len(content)} chars to {p}"


@mcp.tool()
def edit_file(path: str, old_text: str, new_text: str, replace_all: bool = False) -> str:
    """Change part of a file instead of rewriting it. old_text must match exactly
    (spaces, indentation) and appear once unless replace_all is true. Add
    surrounding lines to make it unique. new_text="" deletes. Read the file first."""
    p = _abs(path)
    text = p.read_text()
    if not old_text:
        return "old_text is empty"
    n = text.count(old_text)
    if n == 0:
        return "old_text not found. Read the file again and copy the text exactly."
    if n > 1 and not replace_all:
        return f"old_text appears {n} times. Add context to make it unique, or set replace_all=true."
    p.write_text(text.replace(old_text, new_text) if replace_all
                 else text.replace(old_text, new_text, 1))
    return f"Replaced {n if replace_all else 1} occurrence(s) in {p}"


# --------------------------------------------------------------------------- build / run
@mcp.tool()
def compile(sources: list[str], output: str, flags: list[str] | None = None,
            run: bool = False, run_args: list[str] | None = None) -> str:
    """Compile C or C++ sources. Uses g++ if any file is .cpp/.cc/.cxx, else gcc.
    Default flags: -O2 -Wall (plus -std=c++17 for C++). Add libraries via flags,
    e.g. ["-O2", "-lm", "-lpthread"]. Set run=true to run the program right after
    a successful build."""
    # Pick the compiler from the file extensions, build with default or given flags,
    # and optionally run the program if the build succeeded ([exit 0]).
    cpp = any(Path(s).suffix in (".cpp", ".cc", ".cxx", ".C") for s in sources)
    compiler = "g++" if cpp else "gcc"
    flags = flags if flags is not None else (["-O2", "-Wall", "-std=c++17"] if cpp else ["-O2", "-Wall"])
    cmd = " ".join([compiler, *map(shlex.quote, flags), *map(shlex.quote, sources),
                    "-o", shlex.quote(output)])
    result = _bash(cmd, 300)
    if run and "[exit 0]" in result:
        exe = output if "/" in output else f"./{output}"
        args = " ".join(map(shlex.quote, run_args or []))
        result += f"\n\n--- running {exe} ---\n" + _bash(f"{shlex.quote(exe)} {args}", 120)
    return result


@mcp.tool()
def run_python(file: str | None = None, code: str | None = None,
               args: list[str] | None = None, timeout: int = 120) -> str:
    """Run Python on the Pi: either an existing file (file="script.py") or a code
    snippet (code="print(1+1)"). Runs in the current directory. Install packages
    with run_command, e.g. "pip install --break-system-packages numpy" or inside a venv."""
    # A snippet is saved to a file first, so tracebacks show line numbers.
    a = " ".join(map(shlex.quote, args or []))
    if file:
        return _bash(f"{PYTHON} {shlex.quote(file)} {a}", timeout)
    if code:
        snippet = JOBS_DIR / "_snippet.py"
        JOBS_DIR.mkdir(parents=True, exist_ok=True)
        snippet.write_text(code)
        return _bash(f"{PYTHON} {shlex.quote(str(snippet))} {a}", timeout)
    return "Give either file or code"


# --------------------------------------------------------------------------- jobs
@mcp.tool()
def start_job(name: str, command: str) -> str:
    """Start a long-running command in the background (server, logger, long build).
    Output goes to a log; read it with job_log. Runs in the current directory."""
    if name in jobs and jobs[name]["proc"].poll() is None:
        return f"Job '{name}' is already running (pid {jobs[name]['proc'].pid})"
    JOBS_DIR.mkdir(parents=True, exist_ok=True)
    log = JOBS_DIR / f"{name}.log"
    # start_new_session=True puts the job in its own process group, so stop_job can
    # stop the job and everything it started; output goes to ~/.mcp_jobs/<name>.log.
    proc = subprocess.Popen(["bash", "-c", command], cwd=state["cwd"], stdout=open(log, "w"),
                            stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                            start_new_session=True)
    jobs[name] = {"proc": proc, "cmd": command, "log": log, "started": time.time()}
    return f"Started '{name}' (pid {proc.pid}), log: {log}"


@mcp.tool()
def list_jobs() -> str:
    """List background jobs and whether they are still running."""
    if not jobs:
        return "No jobs"
    out = []
    for n, j in jobs.items():
        rc = j["proc"].poll()
        status = "running" if rc is None else f"exited ({rc})"
        out.append(f"{n}: {status}, pid {j['proc'].pid}, "
                   f"{(time.time() - j['started']) / 60:.1f} min, cmd: {j['cmd']}")
    return "\n".join(out)


@mcp.tool()
def job_log(name: str, lines: int = 50) -> str:
    """Show the last lines of a background job's output."""
    if name not in jobs:
        return f"No job '{name}'"
    text = jobs[name]["log"].read_text(errors="replace").splitlines()
    return _clip("\n".join(text[-lines:]) or "(no output yet)")


@mcp.tool()
def stop_job(name: str) -> str:
    """Stop a background job (SIGTERM, then SIGKILL after 5 s)."""
    if name not in jobs:
        return f"No job '{name}'"
    p = jobs[name]["proc"]
    if p.poll() is not None:
        return f"'{name}' already exited ({p.returncode})"
    os.killpg(p.pid, signal.SIGTERM)
    try:
        p.wait(5)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        p.wait()
    return f"Stopped '{name}'"


# --------------------------------------------------------------------------- server
class TokenAuth(BaseHTTPMiddleware):
    # Rejects requests without the right "Authorization: Bearer <token>" header.
    # Does nothing when MCP_TOKEN is not set. OPTIONS (browser preflight) always passes.
    async def dispatch(self, request, call_next):
        if TOKEN and request.method != "OPTIONS" and \
                request.headers.get("authorization", "") != f"Bearer {TOKEN}":
            return JSONResponse({"error": "unauthorized"}, status_code=401)
        return await call_next(request)


if __name__ == "__main__":
    # Same HTTP setup as hello_server.py: accept sbc.local, answer at the root URL "/".
    app = mcp.streamable_http_app(host="0.0.0.0", streamable_http_path="/")
    app.add_middleware(TokenAuth)
    app.add_middleware(                       # added last = runs first (handles browser preflight)
        CORSMiddleware,
        allow_origins=["*"],
        allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
        allow_headers=["*"],
        expose_headers=["mcp-session-id", "mcp-protocol-version"],
    )
    print(f"raspi MCP on http://0.0.0.0:{PORT}/  start dir {START_DIR}  "
          f"auth: {'token' if TOKEN else 'NONE (anyone on the LAN can use it)'}")
    uvicorn.run(app, host="0.0.0.0", port=PORT, log_level="warning")
```
