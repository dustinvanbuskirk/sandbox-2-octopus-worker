apiVersion: v1
kind: Config
clusters:
- cluster:
    certificate-authority-data: ${cluster_ca}
    server: ${cluster_endpoint}
  name: ${cluster_name}
contexts:
- context:
    cluster: ${cluster_name}
    user: cluster-admin
  name: ${cluster_name}
current-context: ${cluster_name}
users:
- name: cluster-admin
  user:
    token: ${token}