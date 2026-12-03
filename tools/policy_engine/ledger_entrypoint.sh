#!/bin/bash
#
# The ledger container's entrypoint, mounted from this checkout by run_ledger.sh.
#
# CCF's workspace is a Docker volume. The first start creates a network there
# with PDO's start_ccf.sh. Every later start recovers that network, with the
# same contracts, enclaves and ledger signing key. The TLS certificate is new
# each time: CCF gives a recovered service a new identity.
#
# The image's ledger app has to include patches/pdo_tp_enclave_verifier.patch.
# Without it, the first contract created or changed after a recovery crashes
# the ledger.
#
# Usage: ledger_entrypoint.sh INTERFACE

set -e
INTERFACE="$1"
[ -n "$INTERFACE" ] || { echo "Usage: $(basename "$0") INTERFACE" >&2; exit 1; }

source /project/pdo/tools/environment.sh
source ${PDO_HOME}/bin/lib/common.sh

WS=${CCF_LEDGER_DIR}/workspace

# Wait until a command succeeds, while process PID runs.
wait_for() {
    local pid="$1" what="$2"
    shift 2
    until "$@"; do
        kill -0 ${pid} 2>/dev/null || die "the network stopped before ${what}"
        sleep 2
    done
}

# start_ccf.sh copies the network keys out once it has set the network up,
# ledger authority and all. Only then is the network created: a first start
# that stopped before that runs again from the beginning. What it left goes
# first; start_ccf_network.sh would take its service_cert.pem for the new one.
if [ ! -f ${WS}/created ]; then
    rm -rf ${WS:?}/*
    /project/pdo/tools/start_ccf.sh -m build -i "${INTERFACE}" --start &
    START_PID=$!
    wait_for ${START_PID} "it was set up" test -f ${XFER_DIR}/ccf/keys/networkcert.pem
    touch ${WS}/created
    wait ${START_PID}
    exit
fi

export PDO_HOSTNAME=${INTERFACE} PDO_LEDGER_ADDRESS=${INTERFACE} PDO_LEDGER_URL=http://${INTERFACE}:6600
export no_proxy=${INTERFACE},${no_proxy} NO_PROXY=${INTERFACE},${NO_PROXY}

# The ledger to recover from: that of the first start, or of the last recovery
# that opened the network, whose number is in the file recovered. Each recovery
# runs in a new node directory and leaves the one it reads from as it is, so a
# start that stops part way loses nothing. CCF names the ledger and snapshot
# directories it copies into a node after the ones it is given, so they are
# 0.ledger and 0.snapshots in every node.
if [ -f ${WS}/recovered ]; then
    LAST=$(cat ${WS}/recovered)
    FROM=${WS}/pdo_tp_${LAST}_recover_0
else
    LAST=0
    FROM=${WS}/pdo_tp_0
fi
NEXT=$((LAST + 1))
# start_network.py adds _recover to the label.
NODE=${WS}/pdo_tp_${NEXT}_recover_0

# The member keys, which every recovery uses. start_network.py reads the
# identity of the service it recovers from service_cert.pem there.
COMMON=${WS}/common
if [ ! -d ${COMMON} ]; then
    rm -rf ${COMMON}.new
    cp -r ${WS}/pdo_tp_common ${COMMON}.new
    mv ${COMMON}.new ${COMMON}
fi
cp ${FROM}/service_cert.pem ${COMMON}/service_cert.pem

yell recover the ccf network from ${FROM}
# start_network.py with the same options as in start_ccf_network.sh, plus the
# recovery ones. It counts recoveries from 0, and takes a network recovered
# before for one whose recovery failed, so it is told the number of this one.
source ${CCF_LEDGER_DIR}/bin/activate
CURL_CLIENT=ON INITIAL_MEMBER_COUNT=1 \
    python - ${NEXT} ${CCF_BASE}/bin/start_network.py \
        --binary-dir ${CCF_BASE}/bin \
        --enclave-type virtual \
        --enclave-platform virtual \
        --constitution ${CCF_BASE}/bin/actions.js \
        --constitution ${CCF_BASE}/bin/validate.js \
        --constitution ${CCF_BASE}/bin/resolve.js \
        --constitution ${CCF_BASE}/bin/apply.js \
        --ledger-chunk-bytes 5000000 \
        --snapshot-tx-interval 10000 \
        --initial-node-cert-validity-days 365 \
        --initial-service-cert-validity-days 365 \
        --label pdo_tp_${NEXT} \
        --verbose \
        --host-log-level info \
        --workspace ${WS} \
        -p ${CCF_LEDGER_DIR}/lib/libpdoenc \
        -n "local://${INTERFACE}:6600" \
        --recover \
        --ledger-dir ${FROM}/0.ledger \
        --snapshots-dir ${FROM}/0.snapshots \
        --common-dir ${COMMON} <<'EOF' &
import os
import runpy
import sys

count = int(sys.argv.pop(1))
sys.argv.pop(0)
sys.path.insert(0, os.path.dirname(sys.argv[0]))
import infra.network

recover = infra.network.Network.recover
infra.network.Network.recover = lambda self, args: recover(self, args, expected_recovery_count=count)
runpy.run_path(sys.argv[0], run_name="__main__")
EOF
NETWORK_PID=$!
deactivate

network_open() {
    curl -sk --max-time 3 https://${INTERFACE}:6600/node/network | grep -q '"service_status":"Open"' &&
        curl -sk --max-time 3 -o /dev/null -f https://${INTERFACE}:6600/app/commit
}
wait_for ${NETWORK_PID} "it opened" network_open

# The new node holds the whole ledger now.
echo ${NEXT} > ${WS}/recovered.new
mv ${WS}/recovered.new ${WS}/recovered
rm -rf ${FROM}

# What start_ccf_network.sh and start_ccf.sh do once the network is up.
mkdir -p ${PDO_LEDGER_KEY_ROOT}
cp ${NODE}/service_cert.pem ${PDO_LEDGER_KEY_ROOT}/networkcert.pem
cp ${COMMON}/member0_cert.pem ${PDO_LEDGER_KEY_ROOT}/memberccf_cert.pem
cp ${COMMON}/member0_privk.pem ${PDO_LEDGER_KEY_ROOT}/memberccf_privk.pem
source ${CCF_PDO_DIR}/bin/activate
# This finds the signing key already in the recovered store. The attestation
# flag is in the store too, and it can be set only once, so it is not set again.
try ${CCF_PDO_DIR}/bin/ccf_generate_ledger_authority \
    --logfile __screen__ --loglevel WARNING \
    --interface ${INTERFACE} --port 6600
try ${CCF_PDO_DIR}/bin/ccf_fetch_ledger_authority \
    --logfile __screen__ --loglevel WARNING \
    --interface ${INTERFACE} --port 6600
deactivate
try cp ${PDO_LEDGER_KEY_ROOT}/* ${XFER_DIR}/ccf/keys
try chmod a+rw ${XFER_DIR}/ccf/keys/*

yell ccf service recovered on ${PDO_LEDGER_URL}
wait ${NETWORK_PID}
