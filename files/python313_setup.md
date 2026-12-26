# Python 3.13 and MCP on Linux without root

Many Linux servers come with an older Python, but the `mcp` library needs 3.10 or newer. These steps install Python 3.13 and its libraries in one folder of your own. You don't need root or a package manager, and the system Python is not changed.

Replace `user` in `/home/user/` with your own user name.

```text
/home/user/python313/
├── bin/  lib/  ...    Python itself
└── venv/              the libraries
```

Run everything on the server, in one terminal. If a result doesn't match "Expected", stop there.

## 1. Go to your folder and check the CPU

```bash
cd /home/user/
uname -m
```

Expected: `x86_64`. If it says `aarch64`, use `aarch64` instead of `x86_64` in step 2.

## 2. Download Python 3.13.18

```bash
R=20261201
F=cpython-3.13.18+$R-x86_64-unknown-linux-gnu-install_only.tar.gz
B=https://github.com/astral-sh/python-build-standalone/releases/download/$R
curl -fLO "$B/$F"
curl -fLO "$B/SHA256SUMS"
grep " $F\$" SHA256SUMS | sha256sum -c
```

Expected: the file name, then `OK`.

This is the standard Python (CPython), already compiled by the open-source `python-build-standalone` project. python.org offers only source code for Linux.

## 3. Unpack it

```bash
mkdir -p python313
tar xzf "$F" -C python313 --strip-components=1
python313/bin/python3.13 --version
```

Expected: `Python 3.13.18`

## 4. Create the venv and turn it on

```bash
python313/bin/python3.13 -m venv python313/venv
source python313/venv/bin/activate
which python3
```

Expected: `/home/user/python313/venv/bin/python3`

## 5. Update pip

```bash
python3 -m pip install --upgrade pip
```

## 6. Install the libraries

```bash
pip install --only-binary :all: "mcp>=2" uvicorn numpy pandas scipy matplotlib openpyxl pyvisa pyvisa-py pyserial requests paramiko pyyaml tqdm pytest
pip check
```

Expected: `No broken requirements found.`

| Libraries | Used for |
| --- | --- |
| `mcp`, `uvicorn` | MCP server |
| `numpy`, `pandas`, `scipy`, `matplotlib`, `openpyxl` | Data, plots, Excel files |
| `pyvisa`, `pyvisa-py`, `pyserial` | Lab instruments and serial ports |
| `requests`, `paramiko`, `pyyaml`, `tqdm`, `pytest` | Web, SSH, YAML files, progress bars, tests |

Two names differ between installing and importing:

- Install `pyserial`, then use `import serial`. Don't install `serial`, which is an unrelated package.
- Install `pyyaml`, then use `import yaml`.

## 7. Create the test script

```bash
cat > script.py << 'EOF'
import sys
import numpy, pandas, scipy, matplotlib, openpyxl
import pyvisa, serial, requests, paramiko, yaml, tqdm, pytest, uvicorn
from mcp.server.mcpserver import MCPServer

print("Python:", sys.version.split()[0])
print("Path  :", sys.executable)
print("ALL OK")
EOF
```

## 8. Run it

```bash
python3 script.py
```

Expected:

```text
Python: 3.13.18
Path  : /home/user/python313/venv/bin/python3
ALL OK
```

## 9. Turn the venv on at every login

Add it to the end of `.bashrc` (once; running it again adds nothing):

```bash
LINE='[ -f /home/user/python313/venv/bin/activate ] && source /home/user/python313/venv/bin/activate'
grep -qxF "$LINE" ~/.bashrc || printf '\n%s\n' "$LINE" >> ~/.bashrc
```

Log out and back in, then check:

```bash
which python3
```

Expected: `/home/user/python313/venv/bin/python3`, and `(venv)` at the start of the prompt.

- To use the system Python for one session, type `deactivate`.
- Cron jobs and services don't read `.bashrc`. Use the full path there: `/home/user/python313/venv/bin/python3 script.py`

## If something goes wrong

| What you see | Cause | Fix |
| --- | --- | --- |
| Step 2: `404` | Wrong file name | Check the name on the project's releases page |
| Step 2: timeout or `Could not resolve host` | The server can't reach GitHub | Download both files on another computer and `scp` them to `/home/user/`, then run the `R=` and `F=` lines and the `grep` line |
| Step 3: `Permission denied` when running Python | The folder may not allow programs to run | Check `findmnt -T /home/user -no OPTIONS` for `noexec`; if it's there, use another folder |
| Step 6: connection errors | The server can't reach PyPI | Ask IT for the company's pip mirror or proxy settings |
| `No module named ...` | The venv is off | `source /home/user/python313/venv/bin/activate`, then check step 9 |
| The venv stopped working | `python313` or `venv` was moved or renamed | Move it back, or delete `python313/venv` and repeat steps 4 to 6 |

**To remove everything:** delete `/home/user/python313`, and the `python313/venv` line at the end of `~/.bashrc`.
