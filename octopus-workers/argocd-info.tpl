==========================================
ArgoCD Connection Information
==========================================

Cluster: ${cluster_name}
Region: ${aws_region}
Namespace: ${namespace}

==========================================
Access Information
==========================================

Service Type: ${service_type}
Domain: ${domain}

Admin Username: admin
Admin Password: ${admin_password}

%{ if service_type == "LoadBalancer" ~}
==========================================
LoadBalancer Access
==========================================

To get the LoadBalancer URL:
  kubectl get svc argocd-server -n ${namespace} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'

Once you have the LoadBalancer URL, access ArgoCD at:
  https://<loadbalancer-url>

Or use the domain if you've configured DNS:
  https://${domain}

%{ endif ~}
%{ if service_type == "ClusterIP" ~}
==========================================
Port-Forward Access (ClusterIP)
==========================================

Since service type is ClusterIP, you need to port-forward:
  kubectl port-forward svc/argocd-server -n ${namespace} 8080:443

Then access ArgoCD at:
  https://localhost:8080

%{ endif ~}
%{ if service_type == "NodePort" ~}
==========================================
NodePort Access
==========================================

To get the NodePort:
  kubectl get svc argocd-server -n ${namespace} -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}'

Access ArgoCD at:
  https://<node-ip>:<nodeport>

%{ endif ~}
==========================================
ArgoCD CLI Login
==========================================

Install ArgoCD CLI:
  # macOS
  brew install argocd

  # Linux
  curl -sSL -o argocd-linux-amd64 https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
  sudo install -m 555 argocd-linux-amd64 /usr/local/bin/argocd
  rm argocd-linux-amd64

%{ if service_type == "ClusterIP" ~}
After port-forwarding, login:
  argocd login localhost:8080 --username admin --password '${admin_password}' --insecure
%{ else ~}
Login (replace <server-url> with your ArgoCD URL):
  argocd login <server-url> --username admin --password '${admin_password}'
%{ endif ~}

==========================================
Change Admin Password
==========================================

After first login, change the admin password:
  argocd account update-password

Or via UI: User Info → Update Password

==========================================
IAM Configuration
==========================================

IRSA Role ARN: ${irsa_role_arn}

==========================================
Verification Commands
==========================================

# Check ArgoCD pods
kubectl get pods -n ${namespace}

# Check ArgoCD service
kubectl get svc argocd-server -n ${namespace}

# Get admin password again
kubectl -n ${namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d

# Check ArgoCD version
kubectl -n ${namespace} get deploy argocd-server -o jsonpath='{.spec.template.spec.containers[0].image}'

==========================================
Next Steps
==========================================

1. Access the ArgoCD UI using the information above
2. Login with username: admin and the password shown above
3. Change the default admin password immediately
4. Configure your Git repositories
5. Create your first ArgoCD Application

Documentation:
  https://argo-cd.readthedocs.io/

==========================================
Important Security Notes
==========================================

⚠️  Change the default admin password immediately after first login
⚠️  Consider enabling SSO for production environments
⚠️  Review and configure RBAC policies
⚠️  Enable TLS if using LoadBalancer in production

==========================================