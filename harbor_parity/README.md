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

## The reported parity runs

The parity results in the Harbor adapter were produced on one x86_64 Linux host
(Azure VM, 8 vCPU, 32 GB, Docker 29.1.3), with the Harbor side running on the same
host at the same time:

- Model: `gpt-5-mini` (Azure OpenAI deployment `gpt-5-mini`, model version
  `gpt-5-mini-2025-08-07`, version auto-upgrade off). The pinned `langchain-openai`
  drops `temperature=0` for gpt-5 models, so both sides sample at the API default.
- The base image `mirror.gcr.io/python:3.12.11` was pulled once before the runs
  (`docker pull mirror.gcr.io/python:3.12.11`; digest `sha256:c1a5d356…`, the same one
  the Harbor tasks pin), because the mirror rate-limits repeated anonymous pulls.
- Both sides reached the endpoint through the same plain-HTTP relay,
  [`llm-relay.nginx.conf`](llm-relay.nginx.conf) (replace `AZURE_OPENAI_HOST`). The
  host's outbound connections were dropped after a few idle minutes, so a
  non-streaming completion that ran longer hung until the client timeout; the relay
  keeps TCP keepalive probes on its upstream connection and passes requests and
  responses through unchanged.

```bash
docker run -d --name tmb-llm-relay --restart unless-stopped \
  --sysctl net.ipv4.tcp_keepalive_time=60 --sysctl net.ipv4.tcp_keepalive_intvl=30 \
  --sysctl net.ipv4.tcp_keepalive_probes=8 \
  -p <host-ip>:8089:8089 -v $PWD/relay.conf:/etc/nginx/nginx.conf:ro nginx:1.27.5-alpine

# env file: OPENAI_API_KEY=<key>, OPENAI_BASE_URL=http://<host-ip>:8089/openai/v1/
# run 1 on both sides first, then runs 2-3 (the Harbor ramp-up order)
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$PWD:$PWD" -w "$PWD" \
  --env-file <env file> tmb-parity-runner \
  bash harbor_parity/run_parity.sh -w "$PWD/parity-work" -x gpt-5-mini -s 1 -n 1
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$PWD:$PWD" -w "$PWD" \
  --env-file <env file> tmb-parity-runner \
  bash harbor_parity/run_parity.sh -w "$PWD/parity-work" -x gpt-5-mini -s 2 -n 3
```

## Harbor side

See the TimeMachine-bench adapter in
[harbor-index/adapters](https://github.com/harbor-index/adapters) (`src/timemachine-bench`):
the same agent code runs inside the Harbor task container as `timemachine-agent`.
