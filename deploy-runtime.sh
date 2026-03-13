#!/usr/bin/env bash
# -------------------------------------------------------------------
# deploy-runtime.sh — Deploy cucina as a Drove runtime sidecar container.
#
# This script builds the cucina fat jar (if needed), then deploys it
# as a second Drove container that shares the same host volume as the
# DevPod IDE container. The runtime container mounts the workspace
# READ_ONLY and runs the jar using eclipse-temurin:17-jre.
#
# Usage (from inside the DevPod container):
#   ./deploy-runtime.sh
#
# Environment variables (auto-detected from DevPod container env):
#   DROVE_ENDPOINT              — Drove controller URL (required)
#   DROVE_APP_ID                — DevPod app ID (used to derive runtime name)
#   DEVPOD_MACHINE_ID           — Machine ID (for volume path)
#   DROVE_USERNAME / DROVE_PASSWORD — Drove credentials (default: admin/admin)
#   DROVE_AUTH_TOKEN            — Alternative: pre-encoded Basic auth token
#
# Or pass explicitly:
#   DROVE_ENDPOINT=http://host:4000 \
#   RUNTIME_HOST_PATH=/drove/workspaces/abc123 \
#   ./deploy-runtime.sh
# -------------------------------------------------------------------
set -euo pipefail

# ============================================================
# 1. Configuration
# ============================================================
DROVE_ENDPOINT="${DROVE_ENDPOINT:?DROVE_ENDPOINT is required. Set it to your Drove controller URL (e.g. http://host:4000)}"

# Derive workspace path: use explicit override, or standard DevPod path
WORKSPACE_HOST_PATH="${RUNTIME_HOST_PATH:-/drove/workspaces/${DEVPOD_MACHINE_ID:-unknown}}"
WORKSPACE_CONTAINER_PATH="/workspaces"

# Runtime app naming
RUNTIME_APP_NAME="${RUNTIME_APP_NAME:-CUCINA_RUNTIME}"
RUNTIME_APP_VERSION="1"
RUNTIME_APP_ID="${RUNTIME_APP_NAME}-${RUNTIME_APP_VERSION}"

# Runtime container config
RUNTIME_IMAGE="${RUNTIME_IMAGE:-eclipse-temurin:17-jre}"
RUNTIME_CPU="${RUNTIME_CPU:-1}"
RUNTIME_MEMORY_MB="${RUNTIME_MEMORY_MB:-2048}"

# Paths inside the container (volume-mounted from host)
JAR_PATH="${WORKSPACE_CONTAINER_PATH}/cucina/target/cucina-1.0-SNAPSHOT.jar"
CONFIG_PATH="${WORKSPACE_CONTAINER_PATH}/cucina/config-mock.yml"

echo "============================================"
echo "  Cucina Runtime Sidecar Deployer"
echo "============================================"
echo "  Drove endpoint : ${DROVE_ENDPOINT}"
echo "  Runtime app    : ${RUNTIME_APP_ID}"
echo "  Image          : ${RUNTIME_IMAGE}"
echo "  CPU / Memory   : ${RUNTIME_CPU} cores / ${RUNTIME_MEMORY_MB} MB"
echo "  Host volume    : ${WORKSPACE_HOST_PATH}"
echo "  Jar path       : ${JAR_PATH}"
echo "  Config path    : ${CONFIG_PATH}"
echo "============================================"

# ============================================================
# 2. Build auth header
# ============================================================
if [ -n "${DROVE_AUTH_TOKEN:-}" ]; then
  AUTH_HEADER="Authorization: Basic ${DROVE_AUTH_TOKEN}"
else
  AUTH_TOKEN=$(echo -n "${DROVE_USERNAME:-admin}:${DROVE_PASSWORD:-admin}" | base64)
  AUTH_HEADER="Authorization: Basic ${AUTH_TOKEN}"
fi

# ============================================================
# 3. Helper: call Drove API
# ============================================================
drove_api() {
  local method="$1"
  local path="$2"
  shift 2
  curl -skf \
    -X "${method}" \
    -H "Content-Type: application/json" \
    -H "${AUTH_HEADER}" \
    "${DROVE_ENDPOINT}${path}" \
    "$@"
}

# ============================================================
# 4. Build the jar (if not present or if --rebuild flag)
# ============================================================
CUCINA_SRC_DIR="${WORKSPACE_CONTAINER_PATH}/cucina"
if [ ! -f "${CUCINA_SRC_DIR}/target/cucina-1.0-SNAPSHOT.jar" ] || [ "${1:-}" = "--rebuild" ]; then
  echo ""
  echo "[runtime] Building cucina jar..."
  if command -v mvn &>/dev/null; then
    (cd "${CUCINA_SRC_DIR}" && mvn clean package -DskipTests -q)
    echo "[runtime] Build complete."
  else
    echo "ERROR: mvn not found. Build the jar manually first:" >&2
    echo "  cd ${CUCINA_SRC_DIR} && mvn clean package -DskipTests" >&2
    exit 1
  fi
else
  echo ""
  echo "[runtime] Jar already exists, skipping build. Use --rebuild to force."
fi

# Verify jar exists
if [ ! -f "${CUCINA_SRC_DIR}/target/cucina-1.0-SNAPSHOT.jar" ]; then
  echo "ERROR: Jar not found at ${CUCINA_SRC_DIR}/target/cucina-1.0-SNAPSHOT.jar" >&2
  exit 1
fi

# ============================================================
# 5. Destroy existing runtime app (if any)
# ============================================================
echo ""
echo "[runtime] Checking for existing runtime app ${RUNTIME_APP_ID}..."
EXISTING=$(drove_api GET "/apis/v1/applications/${RUNTIME_APP_ID}" 2>/dev/null || echo '{}')
EXISTING_STATE=$(echo "${EXISTING}" | jq -r '.data.state // "NOTFOUND"')

if [ "${EXISTING_STATE}" != "NOTFOUND" ] && [ "${EXISTING_STATE}" != "null" ]; then
  echo "[runtime] Found existing app in state: ${EXISTING_STATE}. Tearing down..."

  # Suspend first (scale to 0)
  if [ "${EXISTING_STATE}" = "RUNNING" ] || [ "${EXISTING_STATE}" = "SCALING_REQUESTED" ]; then
    echo "[runtime] Suspending..."
    SUSPEND_PAYLOAD='{"type":"SUSPEND","appId":"'"${RUNTIME_APP_ID}"'","opSpec":{"timeout":"5m","parallelism":1,"failureStrategy":"STOP"}}'
    drove_api POST "/apis/v1/applications/operations" -d "${SUSPEND_PAYLOAD}" >/dev/null 2>&1 || true

    # Wait for MONITORING state
    for i in $(seq 1 30); do
      STATE=$(drove_api GET "/apis/v1/applications/${RUNTIME_APP_ID}" 2>/dev/null | jq -r '.data.state // "UNKNOWN"')
      if [ "${STATE}" = "MONITORING" ] || [ "${STATE}" = "STOPPED" ]; then
        break
      fi
      sleep 2
    done
  fi

  # Destroy
  echo "[runtime] Destroying..."
  DESTROY_PAYLOAD='{"type":"DESTROY","appId":"'"${RUNTIME_APP_ID}"'","opSpec":{"timeout":"5m","parallelism":1,"failureStrategy":"STOP"}}'
  drove_api POST "/apis/v1/applications/operations" -d "${DESTROY_PAYLOAD}" >/dev/null 2>&1 || true
  sleep 3
  echo "[runtime] Old app destroyed."
fi

# ============================================================
# 6. Create the runtime Drove application spec
# ============================================================
echo ""
echo "[runtime] Creating runtime application ${RUNTIME_APP_ID}..."

APP_SPEC=$(jq -n \
  --arg name "${RUNTIME_APP_NAME}" \
  --arg version "${RUNTIME_APP_VERSION}" \
  --arg image "${RUNTIME_IMAGE}" \
  --argjson cpu "${RUNTIME_CPU}" \
  --argjson memory "${RUNTIME_MEMORY_MB}" \
  --arg host_path "${WORKSPACE_HOST_PATH}" \
  --arg jar_path "${JAR_PATH}" \
  --arg config_path "${CONFIG_PATH}" \
  '{
    name: $name,
    version: $version,
    type: "SERVICE",
    executable: {
      type: "DOCKER",
      url: $image,
      dockerPullTimeout: "120 seconds"
    },
    resources: [
      { type: "CPU", count: $cpu },
      { type: "MEMORY", sizeInMB: $memory }
    ],
    exposedPorts: [
      { name: "main", port: 8080, type: "HTTP" },
      { name: "admin", port: 8081, type: "HTTP" }
    ],
    volumes: [
      { pathInContainer: "/workspaces", pathOnHost: $host_path, mode: "READ_ONLY" }
    ],
    configs: [],
    placementPolicy: { type: "ANY" },
    healthcheck: {
      mode: { type: "HTTP", protocol: "HTTP", portName: "admin", path: "/healthcheck", verb: "GET", successCodes: [200], payload: "", connectionTimeout: "1 second" },
      timeout: "5 seconds",
      interval: "10 seconds",
      attempts: 3,
      initialDelay: "30 seconds"
    },
    readiness: {
      mode: { type: "HTTP", protocol: "HTTP", portName: "admin", path: "/healthcheck", verb: "GET", successCodes: [200], payload: "", connectionTimeout: "1 second" },
      timeout: "5 seconds",
      interval: "10 seconds",
      attempts: 12,
      initialDelay: "30 seconds"
    },
    env: {
      JAVA_OPTS: "-Xms512m -Xmx1536m"
    },
    args: ["java", "-jar", $jar_path, "server", $config_path],
    tags: {
      "managed-by": "devpod-runtime",
      "service": "cucina"
    },
    logging: {
      type: "LOCAL",
      maxSize: "50m",
      maxFiles: 3,
      compress: true
    }
  }'
)

CREATE_PAYLOAD=$(cat <<EOF
{
  "type": "CREATE",
  "spec": ${APP_SPEC},
  "opSpec": {
    "timeout": "5m",
    "parallelism": 1,
    "failureStrategy": "STOP"
  }
}
EOF
)

CREATE_RESP=$(drove_api POST "/apis/v1/applications/operations" -d "${CREATE_PAYLOAD}" 2>&1) || {
  echo "ERROR: Failed to create runtime application." >&2
  echo "${CREATE_RESP}" >&2
  exit 1
}

CREATE_STATUS=$(echo "${CREATE_RESP}" | jq -r '.status // empty')
if [ "${CREATE_STATUS}" != "SUCCESS" ]; then
  echo "ERROR: Drove CREATE returned: ${CREATE_RESP}" >&2
  exit 1
fi
echo "[runtime] Application ${RUNTIME_APP_ID} created."

# ============================================================
# 7. Scale to 1 instance
# ============================================================
echo "[runtime] Scaling to 1 instance..."
SCALE_PAYLOAD=$(cat <<EOF
{
  "type": "SCALE",
  "appId": "${RUNTIME_APP_ID}",
  "requiredInstances": 1,
  "opSpec": {
    "timeout": "5m",
    "parallelism": 1,
    "failureStrategy": "STOP"
  }
}
EOF
)

SCALE_RESP=$(drove_api POST "/apis/v1/applications/operations" -d "${SCALE_PAYLOAD}" 2>&1) || {
  echo "ERROR: Failed to scale runtime application." >&2
  echo "${SCALE_RESP}" >&2
  exit 1
}

# ============================================================
# 8. Wait for HEALTHY
# ============================================================
echo "[runtime] Waiting for instance to become HEALTHY..."
MAX_WAIT=180
ELAPSED=0
SLEEP_INTERVAL=5

while [ ${ELAPSED} -lt ${MAX_WAIT} ]; do
  APP_INFO=$(drove_api GET "/apis/v1/applications/${RUNTIME_APP_ID}" 2>/dev/null) || true
  HEALTHY=$(echo "${APP_INFO}" | jq -r '.data.healthyInstances // 0')
  STATE=$(echo "${APP_INFO}" | jq -r '.data.state // "UNKNOWN"')

  if [ "${HEALTHY}" -ge 1 ] 2>/dev/null; then
    echo "[runtime] ✅ Instance is HEALTHY!"
    break
  fi

  echo "[runtime]   state=${STATE} healthy=${HEALTHY} (${ELAPSED}s / ${MAX_WAIT}s)"
  sleep ${SLEEP_INTERVAL}
  ELAPSED=$((ELAPSED + SLEEP_INTERVAL))
done

if [ ${ELAPSED} -ge ${MAX_WAIT} ]; then
  echo "ERROR: Timed out waiting for runtime to become healthy." >&2
  echo "Check Drove UI or logs for details." >&2
  exit 1
fi

# ============================================================
# 9. Print access info
# ============================================================
echo ""
echo "[runtime] Fetching instance details..."
INSTANCES_RESP=$(drove_api GET "/apis/v1/applications/${RUNTIME_APP_ID}/instances")
INSTANCE_HOST=$(echo "${INSTANCES_RESP}" | jq -r '.data[0].localInfo.hostname')
MAIN_PORT=$(echo "${INSTANCES_RESP}" | jq -r '.data[0].localInfo.ports.main.hostPort')
ADMIN_PORT=$(echo "${INSTANCES_RESP}" | jq -r '.data[0].localInfo.ports.admin.hostPort')

# Resolve external host from DROVE_ENDPOINT
EXTERNAL_HOST=$(echo "${DROVE_ENDPOINT}" | sed -E 's|^https?://||; s|:[0-9]+.*||; s|/.*||')

echo ""
echo "============================================"
echo "  🚀 Cucina Runtime is LIVE!"
echo "============================================"
echo "  App endpoint  : http://${EXTERNAL_HOST}:${MAIN_PORT}"
echo "  Admin endpoint: http://${EXTERNAL_HOST}:${ADMIN_PORT}"
echo "  Healthcheck   : http://${EXTERNAL_HOST}:${ADMIN_PORT}/healthcheck"
echo ""
echo "  Test it:"
echo "    # Create an order"
echo "    curl -X POST http://${EXTERNAL_HOST}:${MAIN_PORT}/orders \\"
echo "      -H 'Content-Type: application/json' \\"
echo "      -d '{\"customerName\":\"Alice\",\"item\":\"Margherita\",\"quantity\":2}'"
echo ""
echo "    # Get an order"
echo "    curl http://${EXTERNAL_HOST}:${MAIN_PORT}/orders/<order-id>"
echo ""
echo "  To redeploy after code changes:"
echo "    cd /workspaces/cucina && mvn clean package -DskipTests && ./deploy-runtime.sh --rebuild"
echo "============================================"
