# dev
$ k apply -k kustomize/overays/dev/
$ k get all -n dev
NAME                           READY   STATUS    RESTARTS   AGE
pod/dev-web-6bd858c6f9-dr9g2   1/1     Running   0          25s

NAME                   TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)   AGE
service/dev-my-nginx   ClusterIP   10.102.83.229   <none>        80/TCP    26s

NAME                      READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/dev-web   1/1     1            1           26s

NAME                                 DESIRED   CURRENT   READY   AGE
replicaset.apps/dev-web-6bd858c6f9   1         1         1       26s

# prod
$ k apply -k kustomize/overays/prod/
$ k get all -n prod
NAME                            READY   STATUS    RESTARTS   AGE
pod/prod-web-6bd858c6f9-bgcvm   1/1     Running   0          10s
pod/prod-web-6bd858c6f9-gd9jv   1/1     Running   0          10s
pod/prod-web-6bd858c6f9-v2nbs   1/1     Running   0          10s

NAME                    TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)   AGE
service/prod-my-nginx   ClusterIP   10.103.136.167   <none>        80/TCP    10s

NAME                       READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/prod-web   3/3     3            3           10s

NAME                                  DESIRED   CURRENT   READY   AGE
replicaset.apps/prod-web-6bd858c6f9   3         3         3       10s