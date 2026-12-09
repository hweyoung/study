


# change helm value
vim /tmp/metrics-values.yaml
Replicas: 2

# helm install
helm upgrade --install metrics metrics-server/metrics-server -f /tmp/metrics-values.yaml


# helm release history 
helm history metric
helm rollback metric 6
helm history metric > /tmp/helm-history.txt

# helm 으로 생성한 리소스 정리
helm uninstall metric -n monitoring

# ---
# $ helm history metric
# REVISION        UPDATED                         STATUS          CHART                   APP VERSION     DESCRIPTION                                                                                                                                              
# 1               Wed Dec  9 07:06:42 2026        superseded      metrics-server-3.14.0   0.9.0           Release "metric" failed: server-side apply failed for object monitoring/metric-metrics-server /v1, Kind=ServiceAccount: namespaces "monitoring" not fo...
# 2               Wed Dec  9 07:06:56 2026        superseded      metrics-server-3.14.0   0.9.0           Upgrade complete                                                                                                                                         
# 3               Wed Dec  9 07:11:09 2026        superseded      metrics-server-3.14.0   0.9.0           Upgrade complete                                                                                                                                         
# 4               Wed Dec  9 07:17:02 2026        superseded      metrics-server-3.14.0   0.9.0           Rollback to 2                                                                                                                                            
# 5               Wed Dec  9 07:19:42 2026        superseded      metrics-server-3.14.0   0.9.0           Upgrade complete                                                                                                                                         
# 6               Wed Dec  9 07:21:00 2026        superseded      metrics-server-3.14.0   0.9.0           Upgrade complete                                                                                                                                         
# 7               Wed Dec  9 07:21:35 2026        superseded      metrics-server-3.14.0   0.9.0           Upgrade complete                                                                                                                                         
# 8               Wed Dec  9 07:22:44 2026        deployed        metrics-server-3.14.0   0.9.0           Rollback to 6                                                                                                                                            
# 
# $ k get all -n monitoring
# NAME                                         READY   STATUS    RESTARTS   AGE
# pod/metric-metrics-server-66d4947ffc-cc9d5   1/1     Running   0          2m1s
# NAME                            TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)   AGE
# service/metric-metrics-server   ClusterIP   10.107.184.236   <none>        443/TCP   16m
# NAME                                    READY   UP-TO-DATE   AVAILABLE   AGE
# deployment.apps/metric-metrics-server   1/1     1            1           16m
# NAME                                               DESIRED   CURRENT   READY   AGE
# replicaset.apps/metric-metrics-server-58597fd64    0         0         0       2m38s
# replicaset.apps/metric-metrics-server-5859bfcc84   0         0         0       2m45s
# replicaset.apps/metric-metrics-server-5bdc4bfff8   0         0         0       11m
# replicaset.apps/metric-metrics-server-66d4947ffc   1         1         1       2m2s
# replicaset.apps/metric-metrics-server-675fd84cf7   0         0         0       16m
# replicaset.apps/metric-metrics-server-7b7b87c5b8   0         0         0       6m1s
# replicaset.apps/metric-metrics-server-dd4888f69    0         0         0       11m

# $ helm history metric > /tmp/helm-history.txt  