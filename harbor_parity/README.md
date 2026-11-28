# Harbor parity: original side

Runs the **unmodified** upstream pipeline from [`agents/README.md`](../agents/README.md)
(`run_init.sh` → `prepare_experiment.sh` → `run_solve_loop_openai.sh` →
`loop_get_patch.sh` → `calc_metrics.py`) on the 10-record parity subset used by the
Harbor adapter, for N runs. Nothing under `agents/`, `benchmark/` or `services/` is
changed; this directory only adds a Linux runner image and a driver script.

| File | Purpose |
|------|---------|
| `parity_repos.txt` | The 10 Verified records of the Harbor `--split parity` subset |
| `Dockerfile` | Linux runner (GNU bash/find/timeout, jq, uv, Docker CLI) for hosts such as macOS |
| `run_parity.sh` | Builds the subset JSONL and runs the upstream pipeline N times |

## Run

```bash
git clone --recursive <this fork> timemachine-bench && cd timemachine-bench
git checkout harbor-parity

# 1. the date-filtered PyPI index, as in the upstream README
docker compose up -d

# 2. runner image
docker build -t tmb-parity-runner harbor_parity

# 3. three runs. The work dir must be an absolute host path mounted at the same
#    path, because the upstream test tool bind-mounts it into test containers.
WORK=$PWD/parity-work
docker run --rm \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$PWD:$PWD" -w "$PWD" \
  -e OPENAI_API_KEY -e OPENAI_BASE_URL \
  tmb-parity-runner \
  bash harbor_parity/run_parity.sh -w "$WORK" -x <model> -n 3
```

Each run leaves `parity-work/run<k>/evaluation_summary.json` (`pass@1`, `prec@1`) and
`parity-work/run<k>/per_repo.jsonl` (per-record `is_test_success`, `prec`, LLM calls,
test executions, tokens), plus the agent logs under `parity-work/run<k>/log/`.
`-s <k>` resumes from run k. On a Linux host the scripts can also be run directly
(`uv`, `jq` and Docker installed) with the same `run_parity.sh` command.

The model is reached through `langchain_openai.ChatOpenAI(model=<model>, temperature=0)`
exactly as upstream, so any OpenAI-compatible endpoint works via `OPENAI_BASE_URL`.

## Harbor side

See the TimeMachine-bench adapter in
[harbor-index/adapters](https://github.com/harbor-index/adapters) (`src/timemachine-bench`):
the same agent code runs inside the Harbor task container as `timemachine-agent`.
