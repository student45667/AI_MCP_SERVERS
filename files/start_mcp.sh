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
echo "AI server:     http://ai.local:8080  (key: see ~/.llama-agent-key on ai machine)"
echo "Stop with Ctrl+C"

cd "$DIR" || exit 1
exec "$PY" "$SERVER"
