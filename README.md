# Kubernetes AI Self-Healing Agent

[![CI](https://github.com/HarShaL-deVopS-MLops/k8s-ai-self-healing-agent/actions/workflows/ci.yml/badge.svg)](https://github.com/HarShaL-deVopS-MLops/k8s-ai-self-healing-agent/actions/workflows/ci.yml)
![Python](https://img.shields.io/badge/python-3.12-blue)
![License](https://img.shields.io/badge/license-MIT-green)

An autonomous agent that **detects** unhealthy Kubernetes pods, **diagnoses** the cause with an LLM, applies a **policy-approved** fix, **verifies** recovery, and **emails** a resolution report. Every run is tracked in **MLflow**.

<p align="center">
  <img src="docs/images/demo.gif" alt="Demo: a broken deployment is detected, diagnosed and fixed automatically" width="800">
</p>

> **The rule that shapes the design: the AI never gets execution authority.**
> The LLM only explains what went wrong. What the agent is allowed to *do* comes from a static, human-written allowlist.

## Why this exists

Most outages are not hard to fix, they are hard to notice and fix quickly, especially outside working hours. This project automates the first response while keeping a hard safety boundary between *understanding* a failure (the LLM) and *acting* on it (deterministic policy).

## Features

- **Detection:** polls a namespace for `CrashLoopBackOff`, `ImagePullBackOff`, `ErrImagePull`, container/config errors, non-zero exits and high restart counts.
- **AI diagnosis:** sends pod status, conditions and events to an LLM that returns severity, root cause, evidence, recommended actions and confidence as JSON.
- **Safe auto-remediation:** only allowlisted fixes, with ownership and drift checks before every patch.
- **Rollout verification:** waits for the Deployment to become fully available before declaring success.
- **Email notifications:** incident, resolution and failure emails, including before/after changes and time to recovery.
- **Audit trail:** parameters, metrics and JSON artifacts for every run in MLflow.
- **Autonomous or supervised:** `AUTO_REMEDIATE=true` for hands-off mode, or `false` to require a `y/N` approval in the terminal.

## How it works

```mermaid
flowchart LR
    A[Scan pods every 30s] --> B[Collect events]
    B --> C[LLM diagnosis, read-only]
    C --> D{Allowlist policy matches?}
    D -- yes --> E[Ownership and state checks]
    E -- pass --> F[Patch Deployment]
    F --> G[Verify rollout]
    G --> H[Resolution email and MLflow run]
    D -- no --> I[Email: manual attention required]
    E -- fail --> I
```

1. **Detect** unhealthy pods in the configured namespace.
2. **Diagnose** with the LLM (the output is validated and clamped: severity must be one of four values, confidence is bounded to 0-1).
3. **Decide** with a static policy, not the AI.
4. **Remediate** by patching the Deployment, then wait for a healthy rollout.
5. **Notify** by email and **record** everything in MLflow.

## Safety model

The LLM has **no execution path**. Patch targets and values come only from `REMEDIATION_POLICIES` in `agent.py`. Cluster data and event messages are treated as untrusted input in the prompt, so a malicious event message can at worst produce a bad explanation, never a bad action.

Before patching, the agent verifies that:

- the pod's ownership chain is **Pod → ReplicaSet → Deployment** and matches the policy
- the container's current **image and command exactly match** the expected values
- the Deployment **has not changed** since detection (re-read right before the patch)

If any check fails, the agent refuses to act and emails that manual attention is required.

Other guardrails: per-pod and per-deployment **cooldown**, **single-namespace scope**, and a loop that **survives email or cycle errors**.

## Demo

| 1. Break two deployments | 2. Detect, diagnose, plan |
|---|---|
| ![break](docs/images/break.png) | ![detect](docs/images/detect.png) |

| 3. Auto-fix applied | 4. Before and after |
|---|---|
| ![autofix](docs/images/autofix.png) | ![before-after](docs/images/before-after.png) |

| 5. Incident email | 6. Resolution email |
|---|---|
| ![incident](docs/images/incident-email.png) | ![resolved](docs/images/resolved-email.png) |

| 7. MLflow runs | 8. MLflow artifacts |
|---|---|
| ![runs](docs/images/mlflow-runs.png) | ![artifacts](docs/images/mlflow-artifacts.png) |

**Result (lab cluster):** a crash-looping Deployment went from detection to a healthy rollout in **8 seconds**, measured from the detection timestamp to the recovery timestamp, so it includes the LLM diagnosis. Timing varies with LLM latency and image pull speed.

## Quick start (local)

**Prerequisites:** Python 3.12, a Kubernetes cluster and `kubectl` access, an Ollama-compatible `/api/chat` LLM endpoint, and an MLflow tracking server.

```bash
git clone https://github.com/HarShaL-deVopS-MLops/k8s-ai-self-healing-agent.git
cd k8s-ai-self-healing-agent

python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

cp .env.example .env        # then edit: LLM endpoint, MLflow URI, API key, SMTP
```

Create the lab namespace and the demo workloads:

```bash
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/demo/
```

Start the agent in one terminal:

```bash
python agent.py
```

Break the demo workloads from another terminal and watch them heal:

```bash
./scripts/break-demo.sh
kubectl -n self-healing-lab get pods -w
```

You should see the incident detected, the diagnosis printed, the patch applied, the rollout become healthy, and a resolution email arrive. The run appears in MLflow with the status `RECOVERED`.

## Configuration

Settings come from environment variables, or a `.env` file next to `agent.py` (real environment variables win).

| Variable | Default | Description |
|---|---|---|
| `INFER_URL` | `http://localhost:11434/api/chat` | Ollama-compatible chat endpoint |
| `INFER_MODEL` | `qwen3:30b-a3b-instruct-2507-q4_K_M` | Model used for diagnosis |
| `INFER_API_KEY` | *(required)* | Bearer token for the endpoint |
| `MLFLOW_TRACKING_URI` | `http://localhost:5000` | MLflow server |
| `SCAN_NAMESPACE` | `self-healing-lab` | Namespace to monitor and remediate |
| `AUTO_REMEDIATE` | `true` | `false` asks for `y/N` approval before each patch |
| `POLL_INTERVAL` | `30` | Seconds between scans |
| `COOLDOWN_SECONDS` | `600` | Do not re-handle the same pod or deployment within this window |
| `ROLLOUT_TIMEOUT` | `180` | Seconds to wait for a healthy rollout |
| `RUN_ONCE` | `false` | Scan once and exit |
| `EMAIL_ENABLED` | `true` | Turn email notifications on or off |
| `SMTP_HOST` / `SMTP_PORT` | *(unset)* / `465` | SMTP server |
| `SMTP_SECURITY` | `ssl` | `ssl` (port 465), `starttls` (port 587) or `none` |
| `SMTP_USER` / `SMTP_PASSWORD` | *(unset)* | SMTP credentials |
| `SMTP_FROM` / `SMTP_TO` | example sender / *(unset)* | Sender and comma-separated recipients |
| `SMTP_DEBUG` | *(unset)* | Set to any value to print the SMTP conversation |

## Run inside the cluster

> The agent is validated on a lab cluster with the two scenarios above. The in-cluster manifests are a starting point: review them and adjust for your environment.

```bash
# 1. Build and push the image
docker build -t ghcr.io/harshal-devops-mlops/k8s-ai-self-healing-agent:1.0.0 .
docker push ghcr.io/harshal-devops-mlops/k8s-ai-self-healing-agent:1.0.0

# 2. Namespace and least-privilege RBAC (pods/events read, deployments get+patch)
kubectl apply -f k8s/00-namespace.yaml -f k8s/rbac.yaml

# 3. Secrets (copy the example, fill it in; k8s/secret.yaml is git-ignored)
cp k8s/secret.example.yaml k8s/secret.yaml
kubectl apply -f k8s/secret.yaml

# 4. Edit image and env values in k8s/agent-deployment.yaml, then deploy
kubectl apply -f k8s/agent-deployment.yaml
kubectl -n self-healing-lab logs -f deploy/self-healing-agent
```

Keep `replicas: 1`, because the cooldown state is held in memory.

## Remediation policies

| Deployment | Triggers | Action |
|---|---|---|
| `self-healing-demo` | `ImagePullBackOff`, `ErrImagePull` | `UPDATE_IMAGE`: `nginx:does-not-exist-self-healing-test` → `nginx:1.27-alpine` |
| `self-healing-crash-demo` | `CrashLoopBackOff`, `ContainerTerminatedNonZero`, `HighRestartCount` | `UPDATE_COMMAND`: `sh -c "exit 1"` → `sh -c "sleep 3600"` |

To add a policy, add an entry to `REMEDIATION_POLICIES` in `agent.py` with the target `container`, the `triggers`, the exact `expected_*` values the agent must find before acting, and the `approved_*` values it will apply. The `expected_*` match is what keeps the agent from touching anything it was not told about.

## Project structure

```
.
├── agent.py                   # the agent (scan, diagnose, remediate, notify, track)
├── requirements.txt
├── Dockerfile
├── .env.example               # configuration template
├── k8s/
│   ├── 00-namespace.yaml
│   ├── rbac.yaml              # least-privilege ServiceAccount, Role, RoleBinding
│   ├── secret.example.yaml
│   ├── agent-deployment.yaml  # run the agent in-cluster
│   └── demo/                  # healthy baseline demo workloads
├── scripts/break-demo.sh      # deliberately breaks the demo workloads
├── docs/images/               # screenshots and demo GIF
└── .github/workflows/ci.yml   # lint, compile, manifest checks
```

## Limitations and roadmap

**Current limitations**

- Remediation is intentionally limited to two allowlisted demo deployments in a single namespace.
- Intended for lab and non-production use.
- Cooldown state is in memory, so it resets when the agent restarts.
- The LLM's diagnosis quality is not yet measured against ground truth.

**Roadmap**

- [ ] Evaluate diagnosis accuracy (precision and recall vs. known failures) and log it in MLflow
- [ ] Prompt versioning and regression tests
- [ ] Slack and Teams notifications
- [ ] Prometheus metrics endpoint
- [ ] Helm chart
- [ ] More policy types (resource limits, probes, rollbacks)

## Tech stack

Python · Kubernetes Python client · Qwen3 (via an Ollama-compatible API) · MLflow · SMTP · Docker · GitHub Actions

## License

MIT, see [LICENSE](LICENSE).
