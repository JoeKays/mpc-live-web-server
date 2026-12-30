#!/bin/sh
# sh package.sh <version>: builds the add-in and makes the zip for the OpenMPC catalog in dist/.
# MPC_VST = a checkout of open-mpc/mpc-vst-plugins.
set -e
cd "$(dirname "$0")"
V=${1:?version}; : "${MPC_VST:?a checkout of open-mpc/mpc-vst-plugins}"
grep -q "^ADDIN_VERSION=$V\$" addin.manifest || { echo "error: addin.manifest has another version than $V" >&2; exit 1; }
sh build.sh arm64
rm -rf dist package; mkdir package
cp addin.manifest LICENSE live-web-server.conf build/arm64/live-web-server build/arm64/live-web-server.so package/
python3 "$MPC_VST/tools/release_addin.py" --dir package --version "$V" --repo JoeKays/mpc-live-web-server --license MIT -o dist \
    --about "One small web server for the pages of scripts and add-ins, port 8616. No password; closed for the network until you allow it on the MPC." \
    --requires "An MPC with 64-bit software (Gen2); tested on the MPC Live III with MPC OS 3.11"
python3 "$MPC_VST/tools/catalog_check.py" dist/*.zip --catalog --expect-id live-web-server --expect-repo JoeKays/mpc-live-web-server
