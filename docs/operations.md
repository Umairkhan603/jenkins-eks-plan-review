# Running a plan review

A change to a worker group's capacity should be traceable to the source, the review and the applied file. The lab separates these responsibilities so they can be tested on a machine without a cloud account.

## Set up a real Jenkins job for manual decisions

1. Use a disposable, private Jenkins instance with Pipeline, Git and Pipeline Input Step installed. Use HTTPS for the controller and configure an authenticated security realm. Keep controller executors at zero.
2. Attach one isolated, single-executor Linux agent with the label `tf-review`. Give it Git, Bash, Python 3, Terraform 1.9.8 and provider download access or a local filesystem mirror. Leave all AWS credentials, profiles and cloud metadata access off the agent. Run trusted revisions only.
3. Create a **Pipeline** job. Pick **Pipeline script from SCM**, **Git**, this public repository's HTTPS URL, branch `*/main` and script path `Jenkinsfile`. Use a protected ref and restrict job configuration, Replay, workspace access and script approval. Do not use pull-request code for a privileged job.
4. Set up reviewer ID `reviewer09` or edit the submitter in a reviewed commit. Separate authors and reviewers. Restrict administrator rights carefully because Jenkins administrators can also respond to input steps.
5. Start the build. In **Plan**, compare the full revision to the change, then check cluster name, endpoint visibility, worker count and mock create count. Compare the digest in **Approval** to the saved plan digest in the console. Abort if anything differs. Approval expires in five minutes.
6. Check **Verify and remove** for an exact output match and an empty state. Record the build URL, revision, reviewer, decision and digest in the change ticket. For aborts, confirm that the apply marker is absent. For failed cleanup, retire the disposable agent and investigate workspace retention.

The test controller in `ci/bootstrap.groovy` is a fixture. It trusts a local Git bundle, runs a separate worker JVM in the same unnetworked container, and creates a temporary test administrator to submit decisions. Never import this bootstrap into a shared controller. It tests control flow, not a production identity or permissions boundary.

## What the two hashes cover

- The graph hash represents the first mock plan's address-to-change mapping, serialized with sorted keys. The full test suite must pass. The summary intentionally omits raw Terraform JSON and generated identity values.
- The plan hash represents the exact binary **local receipt**. The pipeline retains the expected hash in Jenkins for the duration of the input step. The file stays in the same workspace under a private directory with mode 0700. No plan is archived, uploaded or passed via job parameters.
- A digest catches accidental or unauthorized file changes while Jenkins and the agent are trusted. It cannot protect a compromised executor, a malicious Jenkinsfile, or concurrent writes between the hash check and execution. Use disposable single-purpose agents. Only a protected job should hold deployment privileges.

The job disables concurrent builds and holds one agent during review to keep the file on that machine. This costs an executor slot. Terraform also locks its own state during operations. Another job targeting the same remote key would need a shared lock and a deployment queue keyed by environment.

## Production design review (outside the lab)

The cloud root describes a private EKS API, network and IAM roles. Its test values are examples. They do not establish live version availability, route reachability, address space, quotas or add-on compatibility.

| Decision | Acceptance criteria before any funded deployment |
| --- | --- |
| Identity | Short-lived agent role, explicit account and region checks, scoped plan access and separate apply permission. Limit PassRole to the cluster and worker roles and their intended services. Keep platform administration separate from the namespace operator. |
| State | Dedicated encrypted, versioned backend and locking for the pinned Terraform version. A distinct key such as `lab09/eks/terraform.tfstate` must never be shared with lab 08. Limit reads, writes and lock operations to the approved job. |
| Plan | Review the actual cloud plan in a restricted system. Check account, region, replacements, IAM and network changes. Bind approval to its exact hash, revision, backend and expiry. Discard stale plans. |
| Runtime | Validate two private subnet routes, DNS, AWS service access, private API connectivity and a separately authorized read-only Kubernetes verifier. Check both managed worker readiness and add-on health. Namespace permissions alone do not grant node listing. |
| Removal | Review a separate destroy plan. After approval, verify the state and independently verify cluster, node group, ENIs, log group and role inventory. Preserve audit records. |

No live backend configuration, credentials, cloud apply switch or deploy job is shipped.

## Jenkins and a hosted runner

Jenkins retains the input decision, job history and executor configuration. A private worker can sit inside a restricted network, but a team has to patch and isolate it. The hosted runner supplies a clean Linux machine and Docker for each test. It starts the disposable Jenkins job, checks the results and separately tests Kubernetes node readiness. Its success alone says nothing about access to a private EKS endpoint.

## Fault isolation

| Symptom | Check first | Recovery |
| --- | --- | --- |
| Waiting for executor | Label, online status and available slots | Fix the worker attachment. Keep controller executors disabled. |
| Provider installation failure | Lock file, mirror path and Linux architecture | Populate the mirror from a clean initialization. Keep checksum verification enabled. |
| No review prompt | Failed tests, wrong branch or missing plugins | Check the stage before input. Run Terraform tests without verbose JSON for diagnostics. |
| Digest mismatch | Workspace writers and console digest | Discard the file, isolate the agent and start a fresh review. |
| State locked | Owner, backend key and active builds | Wait for the owner. Never force-unlock an active operation. |
| Credentials or endpoint failure in another environment | Expected role, region, DNS and routing | Stop before mutation. Never add cloud keys to this lab to debug an external environment. |

## Cleanup and references

The end-to-end test removes the controller container and its anonymous volume on exit. The Jenkinsfile clears the workspace even after a failed decision. The separate node drill uses its own kubeconfig and deletes its unique Minikube profile. On a local machine, discard only the disposable checkout you created for this exercise. Remove the test image with `docker image rm review09-jenkins:local` if you no longer need it. Avoid global Docker or Minikube cleanup.

- [Jenkins input step](https://www.jenkins.io/doc/pipeline/steps/pipeline-input-step/)
- [Terraform saved plans and file sensitivity](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [Terraform mock providers](https://developer.hashicorp.com/terraform/language/tests/mocking)
- [Jenkins container image](https://github.com/jenkinsci/docker)
