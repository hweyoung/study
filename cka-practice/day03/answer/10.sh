
$ kubeadm certs check-expiration > /tmp/cert-expiration.txt
# CERTIFICATE                EXPIRES                  RESIDUAL TIME   CERTIFICATE AUTHORITY   EXTERNALLY MANAGED
# admin.conf                 Dec 05, 2027 13:23 UTC   361d            ca                      no      
# apiserver                  Dec 05, 2027 13:23 UTC   361d            ca                      no      
# apiserver-etcd-client      Dec 05, 2027 13:23 UTC   361d            etcd-ca                 no      
# apiserver-kubelet-client   Dec 05, 2027 13:23 UTC   361d            ca                      no      
# controller-manager.conf    Dec 05, 2027 13:23 UTC   361d            ca                      no      
# etcd-healthcheck-client    Dec 05, 2027 13:23 UTC   361d            etcd-ca                 no      
# etcd-peer                  Dec 05, 2027 13:23 UTC   361d            etcd-ca                 no      
# etcd-server                Dec 05, 2027 13:23 UTC   361d            etcd-ca                 no      
# front-proxy-client         Dec 05, 2027 13:23 UTC   361d            front-proxy-ca          no      
# scheduler.conf             Dec 05, 2027 13:23 UTC   361d            ca                      no      
# super-admin.conf           Dec 05, 2027 13:23 UTC   361d            ca                      no 