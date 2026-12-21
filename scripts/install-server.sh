#!/usr/bin/env bash
set -euo pipefail

# ANTIC Bare-Metal Linux Server Installer (No Docker required)
# Builds antic-server (native Dart AOT binary) + Flutter Web UI and installs a systemd service.

INSTALL_BIN="/usr/local/bin/antic-server"
WEB_DIR="/var/lib/antic/web"
DATA_DIR="/var/lib/antic/data"
ENV_FILE="/etc/antic-server.env"
SERVICE_FILE="/etc/systemd/system/antic-server.service"

if ! command -v flutter >/dev/null 2>&1 || ! command -v dart >/dev/null 2>&1; then
  echo "Error: Flutter & Dart SDK must be installed in PATH to build from source."
  exit 1
fi

echo "[1/4] Building Flutter Web panel via unified build engine..."
bash scripts/build.sh --target web --profile production --out dist/web

echo "[2/4] Compiling native antic-server binary..."
dart compile exe bin/antic_server.dart -o dist/antic-server

echo "[3/4] Installing binaries & assets (requires sudo)..."
sudo mkdir -p "$WEB_DIR" "$DATA_DIR"
sudo install -m 0755 dist/antic-server "$INSTALL_BIN"
sudo rm -rf "${WEB_DIR:?}/"*
sudo cp -r dist/web/* "$WEB_DIR/"

if [ ! -f "$ENV_FILE" ]; then
  TOKEN="$(head -c 24 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=')"
  sudo tee "$ENV_FILE" >/dev/null <<EOF
ANTIC_HOST=0.0.0.0
ANTIC_PORT=8420
ANTIC_DATA_DIR=$DATA_DIR
ANTIC_WEB_DIR=$WEB_DIR
ANTIC_ACCESS_TOKEN=$TOKEN
# OLLAMA_HOST=http://127.0.0.1:11434
# COMFYUI_HOST=http://127.0.0.1:8188
EOF
  sudo chmod 600 "$ENV_FILE"
  echo "Generated $ENV_FILE with access token: $TOKEN"
fi

echo "[4/4] Installing & starting systemd service..."
sudo tee "$SERVICE_FILE" >/dev/null <<EOF
[Unit]
Description=ANTIC Headless Server & Web Panel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=$ENV_FILE
ExecStart=$INSTALL_BIN
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now antic-server

echo ""
echo "ANTIC Server is running!"
echo "  Health check : curl http://127.0.0.1:8420/api/v1/health"
echo "  Web panel    : http://<your-server-ip>:8420/"
echo "  Config file  : $ENV_FILE"
echo "  Logs         : journalctl -u antic-server -f"
