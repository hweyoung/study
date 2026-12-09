
# helm-hub docs
# https://artifacthub.io/packages/helm/metrics-server/metrics-server

# helm repository add metric-server
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo list


# helm value metric-server > /tmp/metrics-values.yaml
helm show values metrics-server/metrics-server > /tmp/metrics-values.yaml
namespaceOverride: "monitoring"
args:
    - --kubelet-insecure-tls

# helm install
helm upgrade --install metrics metrics-server/metrics-server -f /tmp/metrics-values.yaml

# 적용 후 문제 상황 점검
k logs -n monitoring deploy/metric-metrics-server
k describe apiservice v1beta1.metrics.k8s.io

# ---
# NAME                                          READY   STATUS    RESTARTS   AGE
# pod/metrics-metrics-server-68fdf665b7-bsk4w   0/1     Running   0          41s
# pod/metrics-metrics-server-cb8d759c6-8f8rh    0/1     Running   0          68s

# NAME                             TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)   AGE
# service/metrics-metrics-server   ClusterIP   10.109.65.215   <none>        443/TCP   5m36s

# NAME                                     READY   UP-TO-DATE   AVAILABLE   AGE
# deployment.apps/metrics-metrics-server   0/1     1            0           5m36s

# NAME                                                DESIRED   CURRENT   READY   AGE
# replicaset.apps/metrics-metrics-server-68fdf665b7   1         1         0       41s
# replicaset.apps/metrics-metrics-server-cb8d759c6    1         1         0       5m36s