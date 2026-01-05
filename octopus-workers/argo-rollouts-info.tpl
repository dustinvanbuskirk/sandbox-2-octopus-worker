================================================================================
Argo Rollouts Installation Information
================================================================================

Cluster: ${cluster_name}
Region: ${aws_region}
Namespace: ${namespace}

================================================================================
Dashboard Access
================================================================================

Dashboard Enabled: ${dashboard_enabled}
%{ if dashboard_enabled }Service Type: ${dashboard_service_type}

%{ if dashboard_service_type == "ClusterIP" }Port-Forward Command:
  kubectl port-forward svc/argo-rollouts-dashboard -n ${namespace} 3100:3100

Dashboard URL (after port-forward):
  http://localhost:3100
%{ endif }
%{ if dashboard_service_type == "LoadBalancer" }Get LoadBalancer URL:
  kubectl get svc argo-rollouts-dashboard -n ${namespace} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
%{ endif }
%{ endif }

================================================================================
Argo Rollouts CLI Plugin
================================================================================

Install the kubectl plugin to interact with rollouts:

  curl -LO https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-linux-amd64
  chmod +x kubectl-argo-rollouts-linux-amd64
  sudo mv kubectl-argo-rollouts-linux-amd64 /usr/local/bin/kubectl-argo-rollouts

Verify installation:
  kubectl argo rollouts version

================================================================================
Common Commands
================================================================================

List all rollouts:
  kubectl get rollouts -A

Get rollout status:
  kubectl argo rollouts get rollout <rollout-name> -n <namespace>

Watch rollout progress:
  kubectl argo rollouts get rollout <rollout-name> -n <namespace> --watch

Promote a rollout (move to next step):
  kubectl argo rollouts promote <rollout-name> -n <namespace>

Abort a rollout:
  kubectl argo rollouts abort <rollout-name> -n <namespace>

Retry a failed rollout:
  kubectl argo rollouts retry <rollout-name> -n <namespace>

Restart a rollout:
  kubectl argo rollouts restart <rollout-name> -n <namespace>

View rollout history:
  kubectl argo rollouts history <rollout-name> -n <namespace>

================================================================================
IAM Configuration
================================================================================

IRSA Role ARN: ${irsa_role_arn}

================================================================================
Verification
================================================================================

Check controller pods:
  kubectl get pods -n ${namespace}

Check controller logs:
  kubectl logs -n ${namespace} -l app.kubernetes.io/name=argo-rollouts

View services:
  kubectl get svc -n ${namespace}

================================================================================
Progressive Delivery Strategies
================================================================================

Argo Rollouts supports multiple deployment strategies:

1. Canary Deployments
   - Gradually shift traffic to new version
   - Supports automated analysis
   - Can integrate with metrics providers (Prometheus, Datadog, etc.)

2. Blue-Green Deployments
   - Deploy new version alongside old
   - Switch traffic all at once
   - Easy rollback

3. Traffic Management
   - Integrates with service meshes (Istio, Linkerd, SMI)
   - Works with ingress controllers (ALB, NGINX, Traefik)
   - Native Kubernetes service support

================================================================================
Example Rollout Manifest
================================================================================

apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: example-rollout
spec:
  replicas: 3
  strategy:
    canary:
      steps:
      - setWeight: 20
      - pause: {duration: 1m}
      - setWeight: 40
      - pause: {duration: 1m}
      - setWeight: 60
      - pause: {duration: 1m}
      - setWeight: 80
      - pause: {duration: 1m}
  selector:
    matchLabels:
      app: example
  template:
    metadata:
      labels:
        app: example
    spec:
      containers:
      - name: example
        image: nginx:latest
        ports:
        - containerPort: 80

================================================================================
Integration with ArgoCD
================================================================================

Argo Rollouts works seamlessly with ArgoCD for GitOps workflows:

1. ArgoCD handles the declarative deployment
2. Argo Rollouts manages the progressive delivery strategy
3. Both use the same Rollout CRD

To use with ArgoCD:
  - Define Rollout resources in your Git repository
  - ArgoCD will sync the Rollout to the cluster
  - Argo Rollouts controller manages the deployment strategy

================================================================================
Analysis and Metrics
================================================================================

Argo Rollouts supports automated analysis during deployments:

- Query metrics from providers (Prometheus, Datadog, CloudWatch, etc.)
- Define success/failure thresholds
- Automatically promote or abort based on metrics
- Supports multiple analysis templates

%{ if irsa_role_arn != "Not created" }
CloudWatch Access: Enabled via IRSA
  - Can query CloudWatch metrics during rollouts
  - Supports automated analysis based on CloudWatch data
%{ endif }

================================================================================
For more information, visit:
  https://argo-rollouts.readthedocs.io/
================================================================================