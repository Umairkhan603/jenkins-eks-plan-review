# Jenkins EKS plan review

[![Verify plan review](https://github.com/Umairkhan603/jenkins-eks-plan-review/actions/workflows/verify.yml/badge.svg)](https://github.com/Umairkhan603/jenkins-eks-plan-review/actions/workflows/verify.yml)

An engineer reviews a Terraform plan and clicks approve. How do we know the worker still has the file they reviewed? I ran a Jenkins job three times and changed the saved file during one review. Jenkins accepted the decision, but the worker stopped before Terraform could apply the changed bytes.

The job checks a private EKS design with Terraform's mock AWS provider. It saves a separate plan for a **local review record** and applies that record only after approval. The record identifies the source commit and the proposed resource changes. No AWS account, credentials or deployed infrastructure are needed.

## What happened

[Verified run 52990005711](https://github.com/Umairkhan603/jenkins-eks-plan-review/actions/runs/52990005711) · [source 84c6673](https://github.com/Umairkhan603/jenkins-eks-plan-review/tree/84c6673ef5847adab1200512ca3b0f6af4cb2d39)

| Jenkins build | Test decision | Observed result |
| --- | --- | --- |
| 1 | Reject at the input step | `ABORTED` with no apply |
| 2 | Modify the saved plan while paused, then approve | `FAILURE` with `BLOCKED plan digest mismatch` before apply |
| 3 | Approve unchanged bytes | `SUCCESS` after comparing the stored record and removing it from state |

The outer test expects all three outcomes. It also checks workspace cleanup after every decision. Six Python tests and three Terraform tests passed. The mock plan proposed 20 creates, including a private API and a group with two desired workers. A separate Minikube job brought two **local** nodes to Ready and verified profile and container removal. That drill used one control plane and one worker. Live EKS provisioning, IAM behavior, connectivity and teardown remain untested.

## How the pieces fit

```mermaid
flowchart TD
  A[Git checkout] --> B[Isolated Jenkins controller]
  B --> C[Single executor agent]
  C --> D[EKS mock plan and policy tests]
  D --> E[Local receipt plan and SHA-256]
  E --> F{Jenkins input}
  F -->|Rejected or timed out| G[Clear workspace]
  F -->|Approved| H{Digest unchanged?}
  H -->|No| G
  H -->|Yes| I[Apply saved receipt and check output]
  I --> J[Destroy local record and check state]
  J --> G
  A --> K[Separate Minikube job]
  K --> L[Wait for Ready and remove profile]
```

The [Jenkinsfile](Jenkinsfile) reads from SCM and runs on a worker labeled `tf-review`. The controller has zero executors in the test fixture. [The test driver](ci/exercise.py) submits real Jenkins input decisions using a temporary test account. These are automated checks. The [operations guide](docs/operations.md) explains how to set up a private job for human review and why the test controller should stay disposable.

## Reproduce the checks

Use a fresh Linux x86-64 environment with Git, Bash, Docker Engine, Python 3 and Terraform **1.9.8** on PATH. The controller container has a 5 GiB memory limit. Use the actual Terraform binary, without a wrapper. The first run needs internet access for dependencies.

```bash
git clone https://github.com/Umairkhan603/jenkins-eks-plan-review.git
cd jenkins-eks-plan-review
bash ci/run.sh init
bash ci/run.sh check
terraform -chdir=infra test -no-color
bash ci/run.sh plan
bash ci/jenkins.sh
```

Use a trusted, clean clone. The last command builds a test image, mounts downloaded provider packages read-only and supplies a Git bundle of committed `main`. Jenkins runs with external networking disabled. The agent and controller run as separate JVMs inside that one test container. The controller image is pinned by digest. Plugin resolution and operating-system packages require network access at image build time and can change.

For the separate node drill, use a disposable runner with Minikube, kubectl and Docker. It creates a unique profile and removes it on exit.

```bash
RUNNER_TEMP="$(mktemp -d)" bash ci/nodes.sh
```

## Reading the code

- [infra](infra/) describes the EKS cluster, IAM and subnets. It reuses the [previous EKS lab at 0678f28](https://github.com/Umairkhan603/eks-release-guardrails/tree/0678f28cc516e0299e18a4baec80e8f6cd845759) with a separate environment name and pinned Terraform version. Only validation and mocked tests run here.
- [review.py](ci/review.py) checks the test stream and hashes the resource changes. [inspect_plan.py](ci/inspect_plan.py) permits a single local create and checks the selected values.
- [receipt](receipt/) uses the built-in Terraform provider and its own local state. [run.sh](ci/run.sh) hashes the saved binary again before apply. No pipeline option targets AWS.
- [Verification workflow](.github/workflows/verify.yml) runs both jobs with read-only repository permissions.

## When a check fails

If the worker cannot read `/mirror`, check permissions on the downloaded provider directory. Keep the plan and state private. If a digest differs, discard the file and start a fresh review. Do not reuse the approval. See the [runbook](docs/operations.md) for queue, locking, identity and cleanup details.

The test removes the Jenkins container and its volume. Manual checks leave a plan under `receipt/.private/` in your local clone. Discard the disposable checkout after testing. Never upload plans, state files or raw logs.
