#!/usr/bin/env bash
# Convenience wrapper: real sensor perception (D435 -> elevation_mapping)
# instead of the synthetic MapPublisher.
#
#   TERRAIN=stairs ./run_realtime.sh
#   AUTO_WALK=1 TERRAIN=plum ./run_realtime.sh
#
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec env PERCEPTION=realtime "$HERE/run_demo.sh" "$@"
