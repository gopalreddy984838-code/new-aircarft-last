#!/usr/bin/env bash
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
CLUSTER_NAME="${EKS_CLUSTER_NAME:-aircraft-management-eks}"
NAMESPACE="kube-system"
RELEASE_NAME="aws-load-balancer-controller"
CHART_VERSION="${LBC_CHART_VERSION:-1.13.0}"

command -v aws >/dev/null 2>&1 || { echo "ERROR: AWS CLI is required." >&2; exit 1; }
command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl is required." >&2; exit 1; }
command -v helm >/dev/null 2>&1 || { echo "ERROR: Helm 3 is required." >&2; exit 1; }
command -v terraform >/dev/null 2>&1 || { echo "ERROR: Terraform is required to read the controller role output." >&2; exit 1; }

TF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../infra/terraform" && pwd)"
ROLE_ARN="$(cd "$TF_DIR" && terraform output -raw load_balancer_controller_role_arn)"
VPC_ID="$(aws eks describe-cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" --query 'cluster.resourcesVpcConfig.vpcId' --output text)"

if [[ -z "$ROLE_ARN" || "$ROLE_ARN" == "null" ]]; then
  echo "ERROR: Terraform output load_balancer_controller_role_arn is empty." >&2
  exit 1
fi
if [[ -z "$VPC_ID" || "$VPC_ID" == "None" || "$VPC_ID" == "null" ]]; then
  echo "ERROR: Could not discover the VPC ID for EKS cluster $CLUSTER_NAME." >&2
  exit 1
fi

aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"
kubectl get nodes
helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo update

helm upgrade --install "$RELEASE_NAME" eks/aws-load-balancer-controller \
  --version "$CHART_VERSION" \
  --namespace "$NAMESPACE" \
  --set "clusterName=$CLUSTER_NAME" \
  --set "region=$AWS_REGION" \
  --set "vpcId=$VPC_ID" \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set-string "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn=$ROLE_ARN"

kubectl rollout status deployment/aws-load-balancer-controller \
  --namespace "$NAMESPACE" --timeout=5m

echo "AWS Load Balancer Controller is ready in cluster $CLUSTER_NAME."
