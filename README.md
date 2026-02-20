# Inception Of Things

A small collection of infrastructure and deployment helpers for experimenting
with IoT / edge scenarios and GitOps onboarding using Vagrant, k3d and ArgoCD.

**Quick overview**
- **Project:** collection of scripts and manifests to create local VMs, a k3d
	cluster, and to deploy example apps via ArgoCD.

**Repository structure**
- **bonus/**: helper Makefile and cluster helper configs. See [bonus/Makefile](bonus/Makefile).
- **p1/**: Vagrant setup to create two VMs (server + agent) and provisioning scripts.
	- Vagrantfile: [p1/Vagrantfile](p1/Vagrantfile)
	- Scripts: [p1/scripts](p1/scripts)
- **p2/**: Kubernetes manifests for multiple example applications and scripts to
	install servers. See [p2/confs](p2/confs) and [p2/scripts](p2/scripts).
- **p3/**: k3d + ArgoCD-focused setup with `setup.sh` that creates a k3d cluster
	and deploys ArgoCD. See [p3/scripts/setup.sh](p3/scripts/setup.sh) and
	[p3/confs](p3/confs).
- **shared/**: shared artifacts (e.g., `node-token`).

**Getting started — options**

1) Local k3d + ArgoCD (recommended for GitOps experiments)

- Run the p3 setup script to create a k3d cluster and install ArgoCD:

	`bash p3/scripts/setup.sh`

- The script creates the `p3` k3d cluster, creates `argocd` and `dev`
	namespaces, installs ArgoCD and applies the application manifest located in
	`p3/confs/application.yaml`.

- After the script finishes it prints the ArgoCD admin password. You can then
	port-forward the `argocd-server` service (the script already does this in
	background) and open ArgoCD UI at `http://localhost:8080`.

2) VMs with Vagrant (p1)

- From the `p1` directory run:

	`vagrant up`

- Two VMs are configured in `p1/Vagrantfile`: a server (`efarhatS`) and an
	agent (`efarhatSW`). Provisioning scripts are in `p1/scripts`.

3) Useful Make targets (bonus)

- From `bonus/` you can run `make up` to run the bundled setup script
	(`bonus/scripts/setup.sh`) and helper targets to clean ArgoCD/GitLab/Dev
	namespaces or to delete the k3d cluster:

	`make up`
	`make fclean` (deletes the k3d cluster created by these helpers)

**Where to look next**
- ArgoCD application config: [p3/confs/application.yaml](p3/confs/application.yaml)
- k8s example manifests: [p2/confs](p2/confs)
- Provisioning scripts: [p1/scripts](p1/scripts) and [p2/scripts](p2/scripts)

**Contributing**
- Open an issue or submit a PR with improvements. Keep changes small and
	document any added scripts or manifests.

**License**
- No license file present; add one if you want to publish under a specific
	license.

--
If you'd like, I can also:
- add a short `usage` section per folder with exact commands;
- add a minimal `LICENSE` and `CONTRIBUTING` file.
