# Aircraft Management – AWS EKS deployment

This deployment bundle is tailored to the supplied React/Vite + FastAPI project.
It provisions a new VPC, EKS cluster, managed worker nodes, two ECR repositories,
a GitHub Actions OIDC deployment role, and an IAM role for the AWS Load Balancer
Controller. A companion script installs the controller Helm chart. The frontend
is exposed through an internet-facing Network Load Balancer (NLB); Nginx serves the
React build and reverse-proxies `/backend/*` to the private FastAPI Kubernetes
Service.

**Region:** `ap-south-1` (Mumbai)  
**Cluster:** `aircraft-management-eks`  
**ECR repositories:** `aircraft-management-frontend`, `aircraft-management-backend`

## 1. Project-specific deployment decisions

- The original frontend read `import.meta.VITE_API_BASE_URL`. Vite exposes build
  variables through `import.meta.env`; this was corrected.
- The original frontend container ran the Vite development server. It is now a
  multi-stage Node build served by Nginx on port 8080.
- The frontend uses the same-origin `/backend` path in Kubernetes. Nginx strips
  that prefix and proxies to `aircraft-backend:8000`, so a public backend service
  and browser CORS access are not required.
- FastAPI runs with Uvicorn in a non-root container. Its bundled maintenance PDF
  remains at `backend/data/AeroTech_ATX200_Maintenance_Manual.pdf`, the path the
  API already uses. The workbook is also copied into the image.
- AI Credits credentials are injected at deployment time as a Kubernetes Secret.
  Do not commit `.env` files or API keys.
- Health probes use the existing `GET /testing/health` endpoint.

## 2. Prerequisites

Install locally:

- AWS CLI v2, authenticated to the target AWS account with permissions to create
  VPC, EKS, IAM, ECR, EC2, ELB and related resources.
- Terraform >= 1.10.
- `kubectl` compatible with the EKS Kubernetes version.
- Helm 3.x.
- Git and Docker (for optional local image builds).

Check the active account before provisioning:

```bash
aws sts get-caller-identity
aws configure get region
```

The Terraform configuration defaults to Kubernetes `1.34`. Confirm that this
version is offered for EKS in `ap-south-1` when you deploy. If not, set
`kubernetes_version` in `terraform.tfvars` to a currently supported EKS version.

## 3. Configure Terraform

Terraform uses a local state file (`terraform.tfstate`) in `infra/terraform`.
There is no S3 backend to create or configure, so initialization is one command
and does not ask for bucket, key, or region values.

From the repository root:

```bash
cd infra/terraform
terraform init
```

The AWS region, project name, environment, VPC CIDR, EKS version, and node sizes
already have defaults. Terraform will not ask for these values.

Before applying, set the real GitHub repository owner and repository name in
`variables.tf` (replace the two `CHANGE_ME` defaults), or create
`terraform.tfvars` with:

```hcl
github_owner      = "YOUR_GITHUB_USERNAME_OR_ORG"
github_repository = "YOUR_REPOSITORY_NAME"
github_branch     = "main"
```

Then run:

```bash
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

The GitHub owner and repository must match the repository that runs the workflow.
They are needed for the GitHub OIDC trust policy. Do not apply with `CHANGE_ME`,
or GitHub Actions will not be able to assume the deployment role.

Terraform creates the VPC, NAT gateway, EKS cluster, managed node group, ECR
repositories, GitHub OIDC provider and deploy role, EKS access entry, and the
AWS Load Balancer Controller IAM role. The Helm chart is installed once using the
command in the next section. The VPC uses one NAT gateway to reduce
cost; this is not multi-AZ NAT high availability.

### If the GitHub OIDC provider already exists

AWS allows one GitHub OIDC provider per issuer URL in an account. If Terraform
reports that `https://token.actions.githubusercontent.com` already exists,
import that provider instead of trying to create a duplicate:

```bash
aws iam list-open-id-connect-providers
terraform import aws_iam_openid_connect_provider.github arn:aws:iam::YOUR_ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com
terraform plan
```

Review the imported provider's audience/thumbprint configuration before applying.

Save the Terraform outputs:

```bash
terraform output
terraform output -raw github_deploy_role_arn
terraform output -raw ecr_frontend_repository_url
terraform output -raw ecr_backend_repository_url
terraform output -raw load_balancer_controller_role_arn
```

Install the AWS Load Balancer Controller once (required before deploying the
frontend `LoadBalancer` Service). From the repository root, run this script after
Terraform has completed successfully:

```bash
./scripts/install-aws-load-balancer-controller.sh
```

The script configures kubeconfig, reads the VPC and IRSA role from AWS/Terraform,
installs the pinned Helm chart, and waits for the controller Deployment to become
ready. It is safe to rerun after an interrupted installation.

## 4. Configure GitHub repository settings

In GitHub, open **Settings → Secrets and variables → Actions**.

Create repository variable:

| Name | Value |
|---|---|
| `AWS_DEPLOY_ROLE_ARN` | Value of `terraform output -raw github_deploy_role_arn` |

Create repository secrets:

| Name | Value |
|---|---|
| `AI_CREDITS_API_KEY` | Your AI Credits API key |
| `AI_CREDITS_BASE_URL` | Your AI Credits OpenAI-compatible API base URL |

Optional repository variable:

| Name | Value |
|---|---|
| `AI_CREDITS_MODEL` | Model name; default in the application is `gpt-4o-mini` |

The workflow injects the optional `AI_CREDITS_MODEL` repository variable into the
rendered backend Deployment; when unset, it uses `gpt-4o-mini`. ECR tags include
both the commit SHA and GitHub Actions run attempt so retries do not collide with
immutable tags from an earlier attempt.

The GitHub repository owner/name and branch in Terraform must exactly match the
repository that runs the workflow. The IAM trust policy intentionally allows only
that branch to assume the deployment role.

## 5. Deploy

Push the project to the configured GitHub repository's `main` branch. The workflow
`.github/workflows/deploy.yml` will:

1. Install backend dependencies and compile-check Python source.
2. Install frontend dependencies with `npm ci` and run `npm run build`.
3. Authenticate to AWS using GitHub OIDC (no stored AWS access keys).
4. Build and push immutable SHA-tagged frontend/backend images to ECR.
5. Create/update the backend Kubernetes Secret from GitHub Secrets.
6. Render and apply the Kubernetes manifests.
7. Wait for both Deployments to roll out and print the frontend NLB hostname.

The workflow runs on pushes to `main` (except documentation and `infra/**` only
changes) and can also be started manually from **Actions**.

## 6. Verify the deployment

```bash
aws eks update-kubeconfig --region ap-south-1 --name aircraft-management-eks
kubectl get nodes
kubectl get pods
kubectl get svc aircraft-frontend
kubectl describe svc aircraft-frontend
kubectl logs deployment/aircraft-backend --tail=100
```

Get the public hostname:

```bash
kubectl get svc aircraft-frontend \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

Open `http://<hostname>`. The NLB can take several minutes to become active.
Check the AWS Load Balancer Controller if the service remains pending:

```bash
kubectl get deployment -n kube-system aws-load-balancer-controller
kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=150
kubectl describe svc aircraft-frontend
```

Check backend health through the frontend proxy:

```bash
curl -i "http://<hostname>/backend/testing/health"
```

## 7. Local Docker validation (optional)

From the repository root:

```bash
docker build -f backend/Dockerfile -t aircraft-backend:local backend
docker build -f frontend/Dockerfile \
  --build-arg VITE_API_BASE_URL=/backend \
  -t aircraft-frontend:local frontend
```

For a local Compose setup, configure Nginx's `aircraft-backend` upstream to the
backend container name on a shared Docker network, or run the frontend with
`VITE_API_BASE_URL=http://localhost:8000` for Vite development mode.

## 8. Security and operational notes

- Do not commit `.env`, Terraform state (`terraform.tfstate`), `terraform.tfvars`,
  API keys, or rendered Secret manifests. `.gitignore` excludes these files.
- Terraform state is local in this simplified setup. Back it up securely and do
  not run concurrent Terraform operations from multiple machines. You can migrate
  to a remote S3 backend later if you need shared state.
- ECR image tags are immutable and image scanning on push is enabled.
- The backend is private inside the cluster; only the frontend NLB is public.
- The GitHub deployment role can push only to these two ECR repositories and has
  namespace-scoped EKS admin access to `default`. Restrict the branch in Terraform.
- The AWS Load Balancer Controller role is separate from the application pods.
- The default EKS node group is two `t3.medium` On-Demand instances (min 1/max 3).
  This is a starting point, not a workload capacity guarantee. The maintenance
  analytics and PDF-to-LLM request may need more memory/CPU depending on file size
  and concurrent requests.
- The deployment currently uses HTTP on the NLB. For production internet use,
  configure a domain and TLS certificate in ACM and add an HTTPS listener / TLS
  termination. Do not send sensitive data over public HTTP.
- One NAT gateway, EKS control plane, EC2 worker nodes, ECR storage, NLB, and data
  transfer incur AWS charges. This is not a free-tier guarantee. Destroy resources
  when no longer needed, after backing up anything important.
- Terraform `destroy` removes the cluster and networking. ECR repositories use
  `force_delete = false`, so delete repository images intentionally before destroy
  if ECR prevents repository deletion.

## 9. Troubleshooting

**GitHub OIDC `AccessDenied`**: verify `AWS_DEPLOY_ROLE_ARN`, repository owner/name,
branch, workflow `id-token: write`, and Terraform trust policy `sub` condition.

**EKS access denied**: verify the GitHub role has an EKS access entry and the
`AmazonEKSAdminPolicy` association for namespace `default`.

**Image pull errors**: verify ECR push succeeded, image URI/tag in Deployment is
correct, and the EKS node role has ECR pull permissions (the EKS managed node group
role created by the EKS module includes the standard worker ECR permissions).

**Backend pods fail readiness**: inspect `kubectl logs deployment/aircraft-backend`
and confirm the image contains `backend/data/AeroTech_ATX200_Maintenance_Manual.pdf`.

**AI prediction fails**: verify both `AI_CREDITS_API_KEY` and
`AI_CREDITS_BASE_URL` are present in GitHub Secrets, then rerun the deployment to
refresh the Kubernetes Secret. Check backend logs for provider-side errors.

**Frontend loads but API calls fail**: confirm the frontend image was built with
`VITE_API_BASE_URL=/backend`, `kubectl get endpoints aircraft-backend` returns
pod IPs, and Nginx logs show no upstream resolution errors.
