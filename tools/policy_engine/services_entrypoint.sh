#!/bin/bash
#
# The services container's entrypoint, mounted from this checkout by
# run_services.sh.
#
# The services keep their configuration, keys and data in Docker volumes. The
# first start has PDO's start_services.sh create the services there. Every
# later start has it restart the same services, with their data.
#
# Usage: services_entrypoint.sh INTERFACE LEDGER_URL

set -e
INTERFACE="$1"
LEDGER_URL="$2"
[ -n "$INTERFACE" ] && [ -n "$LEDGER_URL" ] || { echo "Usage: $(basename "$0") INTERFACE LEDGER_URL" >&2; exit 1; }

source /project/pdo/tools/environment.sh

# PDO 0.4.29 cannot restart an enclave service from the data it saved:
# save_to_file leaves out the interpreter, which read_from_file requires, and
# read_from_file expects 2 fields of public enclave data where there are 3. Fix
# both before any enclave service starts, so that what it saves can be read
# back. Remove this once the image is built from a PDO that has the fix.
${PDO_INSTALL_ROOT}/bin/python - ${PDO_INSTALL_ROOT}/lib/python3.10/site-packages/pdo/eservice/pdo_helper.py <<'EOF'
import sys

path = sys.argv[1]
with open(path) as f:
    source = f.read()
fixes = [
    (
        "        enclave_info['enclave_id'] = self.enclave_id\n",
        "        enclave_info['enclave_id'] = self.enclave_id\n"
        "        enclave_info['interpreter'] = self.interpreter\n",
    ),
    (
        "assert public_enclave_data and len(public_enclave_data) == 2",
        "assert public_enclave_data and len(public_enclave_data) == 3",
    ),
]
for old, new in fixes:
    if source.count(old) != 1:
        sys.exit(f"{path} is not the PDO 0.4.29 code this fix is for: {old.strip()!r}")
    source = source.replace(old, new)
with open(path, "w") as f:
    f.write(source)
EOF

if [ -f ${PDO_HOME}/etc/created ]; then
    # The saved configuration binds every service to the address of the first
    # start, so a restart has to use the same one.
    if ! grep -qF "http://${INTERFACE}:" ${PDO_HOME}/etc/site.toml; then
        echo "These services were created for another address than ${INTERFACE}:" >&2
        grep -m1 -oE 'http://[^:"]+' ${PDO_HOME}/etc/site.toml >&2
        exit 1
    fi
    MODE=skip
else
    MODE=build
fi
/project/pdo/tools/start_services.sh -m ${MODE} -c 5 -i "${INTERFACE}" -l "${LEDGER_URL}" &
START_PID=$!
if [ ${MODE} = build ]; then
    # start_services.sh copies site.toml out once every service answers. Only
    # then are the services created: a first start that stopped before that
    # runs again from the beginning.
    until [ -f ${XFER_DIR}/services/etc/site.toml ]; do
        kill -0 ${START_PID} 2>/dev/null || { echo "The services stopped before they were set up" >&2; exit 1; }
        sleep 2
    done
    touch ${PDO_HOME}/etc/created
else
    # start_services.sh copies site.toml out only when it creates the services.
    cp ${PDO_HOME}/etc/site.toml ${XFER_DIR}/services/etc/site.toml
    chmod a+rw ${XFER_DIR}/services/etc/site.toml
fi
wait ${START_PID}
