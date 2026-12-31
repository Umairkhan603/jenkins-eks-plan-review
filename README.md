# Jenkins EKS plan review

A reviewer approves a Terraform plan. What happens if someone changes the file before the apply step? This lab runs the same Jenkinsfile three times to check rejection, a changed plan, and approval of the original file.

The EKS configuration runs against Terraform's mock AWS provider. A separate Terraform root stores a short review receipt locally. No cloud credentials are needed. The only apply and destroy steps target this local record.

## Run the lab

Use a disposable Linux x86-64 checkout of main with Terraform 1.9.8, Docker, Git, Bash and Python 3. The build downloads the AWS provider, Jenkins image and plugins. The Jenkins test container runs without external networking.

```sh
bash ci/run.sh init
bash ci/run.sh check
terraform -chdir=infra test
bash ci/run.sh plan
bash ci/jenkins.sh
```

Only use trusted source. Keep the temporary workspace private and discard it when finished. Never upload a binary plan, state or credentials. The local test driver submits automated decisions. No human or AWS deployment is involved.

The [EKS baseline](https://github.com/Umairkhan603/eks-release-guardrails/tree/0678f28cc516e0299e18a4baec80e8f6cd845759) comes from the preceding lab in this series. This lab uses a different cluster name and a separate local backend.
