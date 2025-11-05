all: up

up:
	sudo bash scripts/setup.sh

clean-gitlab:
	sudo helm uninstall gitlab -n gitlab || true
	sudo kubectl delete all --all -n gitlab
	sudo kubectl delete ns gitlab

clean-argocd:
	sudo helm uninstall argocd -n argocd || true
	sudo kubectl delete all --all -n argocd
	sudo kubectl delete ns argocd

clean-dev:
	sudo kubectl delete all --all -n dev
	sudo kubectl delete ns dev

clean-namespaces: clean-gitlab clean-argocd clean-dev

fclean: clean-namespaces
	sudo k3d cluster delete my-cluster
