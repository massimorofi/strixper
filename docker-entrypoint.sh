#!/bin/sh
data_dir="${STRIXPER_DATA_DIR:-/app/backend/data}"
mcp_config="${data_dir}/mcp_servers.json"
if [ ! -e "$mcp_config" ]; then
  mkdir -p "$data_dir"
  cp /mcp-servers/tieline/strixper-mcp-config.json "$mcp_config"
  chmod 600 "$mcp_config"
fi

# Seed/merge LLM runner configs from the image so newly shipped configs
# are available even when a persistent data volume already exists.
baked_configs="/opt/strixper-defaults/llm_runner_configs.json"
live_configs="${data_dir}/llm_runner_configs.json"
if [ -f "$baked_configs" ]; then
  mkdir -p "$data_dir"
  if [ ! -e "$live_configs" ]; then
    cp "$baked_configs" "$live_configs"
  else
    python3 - "$baked_configs" "$live_configs" << 'PY'
import json, sys
baked_path, live_path = sys.argv[1], sys.argv[2]
try:
    with open(baked_path) as f:
        baked = json.load(f)
    with open(live_path) as f:
        live = json.load(f)
except Exception:
    sys.exit(0)
baked_list = baked.get("configs", baked) if isinstance(baked, dict) else baked
live_list = live.get("configs", live) if isinstance(live, dict) else live
if not isinstance(baked_list, list) or not isinstance(live_list, list):
    sys.exit(0)
by_key = {}
for i, c in enumerate(live_list):
    if isinstance(c, dict):
        by_key[(c.get("id"), c.get("name"))] = i
changed = 0
for c in baked_list:
    if not isinstance(c, dict):
        continue
    key = (c.get("id"), c.get("name"))
    if key in by_key:
        live_list[by_key[key]] = c
        changed += 1
    else:
        live_list.append(c)
        by_key[key] = len(live_list) - 1
        changed += 1
if changed:
    if isinstance(live, dict):
        live["configs"] = live_list
    else:
        live = live_list
    with open(live_path, "w") as f:
        json.dump(live, f, indent=2)
PY
  fi
fi

exec uvicorn app.main:app --host "${BIND_HOST}" --port "${BIND_PORT}"
