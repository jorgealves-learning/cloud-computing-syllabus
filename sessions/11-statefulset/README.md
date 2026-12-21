# Session 11: StatefulSet

What the demo shows: why a database is a StatefulSet and not a Deployment. Each Pod of a StatefulSet has a stable name, a stable DNS name and its own volume, which come back the same after the Pod is deleted. The demo uses a busybox web server, not a database: writing the StatefulSet for your project's database is part of the project. Official documentation: https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/ and the tutorial https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/.

| File | What it shows |
|------|---------------|
| `statefulset.yaml` | A headless Service, a StatefulSet with 3 replicas, and `volumeClaimTemplates`. |

## Run it

From the root of the repository, use the `lab` profile for this demo. If you deleted it in session 08, recreate it with `minikube start -p lab --driver docker --nodes 2 --cni calico` (use `--nodes 1` if needed). Run `kubectl config use-context lab`, and if `local-path` is not the only default StorageClass, run `./sessions/05-k8s-config/storage.sh lab` before continuing.

```bash
./scripts/load-images.sh lab      # busybox:1.37 is in images.txt
kubectl apply -f sessions/11-statefulset/statefulset.yaml
kubectl get pods -l app=echo -w   # echo-0, then echo-1, then echo-2: one at a time, in order
kubectl get pvc                   # data-echo-0, data-echo-1, data-echo-2: one volume per Pod
```

A stable DNS name per Pod, through the headless Service:

```bash
kubectl run client --rm -it --image=busybox:1.37 --restart=Never -- \
  wget -qO- http://echo-1.echo:8080/log.txt
```

Delete a Pod. It comes back with the same name and the same volume, so the file has two lines:

```bash
kubectl delete pod echo-1
kubectl get pods -l app=echo -w
kubectl run client --rm -it --image=busybox:1.37 --restart=Never -- \
  wget -qO- http://echo-1.echo:8080/log.txt
```

Scale down. The Pods go in reverse order, the volumes stay:

```bash
kubectl scale statefulset echo --replicas=1
kubectl get pods,pvc -l app=echo  # echo-0 only; the three PVCs stay
```

Compare with session 05: a Deployment with a PVC shares **one** volume between every replica, and its Pods get random names. A StatefulSet gives each replica its own identity and volume.

Clean up. Deleting the StatefulSet does not delete its PVCs:

```bash
kubectl delete -f sessions/11-statefulset/statefulset.yaml
kubectl get pvc                   # still there
kubectl delete pvc -l app=echo    # the controller copies the selector labels onto the PVCs
```
