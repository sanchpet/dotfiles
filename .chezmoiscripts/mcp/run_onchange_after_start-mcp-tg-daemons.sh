#!/bin/sh
# Give the two Telegram MTProto daemons their credentials and start them: mcp-tg (the owner's
# account) and mcp-tg-agent (the agent's own). The binary is declared in dot_config/mise/config.toml
# and runs as two HTTP daemons, Library/LaunchAgents/dev.sanchpet.mcp-tg{,-agent}.plist; their
# registrations with the Claude profile are entries in .chezmoidata/mcp-servers.toml.
#
# revision: 4  — bump to force a re-run after editing the intent below.
#
# The credentials are NOT in this repo. They come from Vault at apply time
# (homelab/telegram/mcp-tg, kind=credential) into ~/.config/mcp-tg/env (0600), which keeps a
# Telegram account credential out of git while still letting a fresh machine converge. VAULT_ADDR
# from the environment wins (default: the hub Vault over wg-mgmt); an unreachable Vault skips this step with
# a message — bootstrap must not hard-fail on a reachability problem.
set -eu

VAULT_PATH="homelab/telegram/mcp-tg"
VAULT_ADDR="${VAULT_ADDR:-https://vault.hub.sanch.pet}"
export VAULT_ADDR

command -v mcp-tg >/dev/null 2>&1 || { echo "mcp-tg: binary not on PATH (mise not applied yet?) — skipping"; exit 0; }
command -v vault  >/dev/null 2>&1 || { echo "mcp-tg: vault not on PATH — skipping"; exit 0; }

ENV_FILE="$HOME/.config/mcp-tg/env"

app_id=$(vault kv get -field=app_id "$VAULT_PATH" 2>/dev/null || true)
app_hash=$(vault kv get -field=app_hash "$VAULT_PATH" 2>/dev/null || true)

if [ -n "$app_id" ] && [ -n "$app_hash" ]; then
  mkdir -p "$(dirname "$ENV_FILE")"
  (umask 077 && printf 'export TELEGRAM_APP_ID=%s\nexport TELEGRAM_APP_HASH=%s\n' "$app_id" "$app_hash" > "$ENV_FILE")
elif [ ! -r "$ENV_FILE" ]; then
  echo "mcp-tg: could not read $VAULT_PATH (Vault unreachable or token expired) — skipping."
  echo "        Re-run 'chezmoi apply' with Vault reachable (VAULT_ADDR) and a valid token."
  exit 0
fi

# The daemons' guard exits cleanly while the env file is missing, so start them now that it exists;
# bootstrap first, since a plist chezmoi has just written is not loaded until the next login.
for name in mcp-tg mcp-tg-agent; do
  launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/dev.sanchpet.$name.plist" 2>/dev/null || true
  launchctl kickstart -k "gui/$(id -u)/dev.sanchpet.$name" 2>/dev/null || true
done
