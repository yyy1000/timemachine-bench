#!/bin/bash
# Original side of the Harbor parity experiment: runs the unmodified upstream
# pipeline from agents/README.md on the parity subset, N times.
#
#   run_init.sh (once) -> for each run: prepare_experiment.sh ->
#   run_solve_loop_openai.sh -> loop_get_patch.sh -> calc_metrics.py
#
# Usage (inside the runner container, see harbor_parity/README.md):
#   bash harbor_parity/run_parity.sh -w <abs work dir> -x <model> [-n 3] [-r harbor_parity/parity_repos.txt]
set -euo pipefail

usage() {
  echo "usage: $0 -w WORK_DIR -x OPENAI_MODEL_NAME [-n RUNS] [-r REPO_LIST] [-s START_RUN]" >&2
  exit 1
}

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK_DIR=""
MODEL=""
RUNS=3
START=1
REPO_LIST="${ROOT}/harbor_parity/parity_repos.txt"
while getopts ":w:x:n:r:s:h" opt; do
  case "$opt" in
    w) WORK_DIR=$OPTARG ;;
    x) MODEL=$OPTARG ;;
    n) RUNS=$OPTARG ;;
    r) REPO_LIST=$OPTARG ;;
    s) START=$OPTARG ;;
    *) usage ;;
  esac
done
[ -n "${WORK_DIR}" ] && [ -n "${MODEL}" ] || usage
case "${WORK_DIR}" in /*) ;; *) echo "WORK_DIR must be absolute (it is bind-mounted into test containers)" >&2; exit 1 ;; esac
: "${OPENAI_API_KEY:?OPENAI_API_KEY must be set}"

mkdir -p "${WORK_DIR}"
SUBSET="${WORK_DIR}/parity.jsonl"
jq -c --rawfile names "${REPO_LIST}" \
  'select(.repo_name as $n | ($names | split("\n") | index($n)))' \
  "${ROOT}/benchmark/data/v1/timemachine-bench-verified.jsonl" > "${SUBSET}"
echo "parity subset: $(wc -l < "${SUBSET}") repositories"

cd "${ROOT}/agents"
uv sync --frozen
cd "${ROOT}/agents/src"

BASE="${WORK_DIR}/base"
if [ ! -d "${BASE}/asset" ]; then
  uv run bash runners/setup/run_init.sh -i "${SUBSET}" -s "${BASE}"
fi

for k in $(seq "${START}" "${RUNS}"); do
  EXP="${WORK_DIR}/run${k}"
  echo "=== run ${k}: ${EXP}"
  uv run bash runners/setup/prepare_experiment.sh -b "${BASE}" -e "${EXP}"
  # the loop asks once whether the time machine is reachable; it is (README step 1)
  echo y | uv run bash runners/main/run_solve_loop_openai.sh -i "${SUBSET}" -e "${EXP}" -x "${MODEL}"
  uv run bash evaluation/loop_get_patch.sh -i "${SUBSET}" -e "${EXP}" -b "${BASE}"
  uv run python evaluation/calc_metrics.py -i "${SUBSET}" -e "${EXP}" | tee "${EXP}/per_repo.jsonl"
  cat "${EXP}/evaluation_summary.json"
done
