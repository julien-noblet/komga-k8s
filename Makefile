.PHONY: help update-image-hashes validate diff status logs restart describe events port-forward watch setup-rclone sync-comics-manual logs-sync status-sync sync-local-to-gdrive sync-gdrive-to-local apply delete clean apply-prod status-prod logs-prod diff-prod check-prod restart-prod describe-prod events-prod port-forward-prod watch-prod

NAMESPACE := komga
OVERLAY := k8s/overlays/prod
KOMGA_IMAGE_NAME := ghcr.io/gotson/komga
KOMGA_IMAGE_TAG ?= 1.30.3

help: ## Afficher l'aide
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-24s\033[0m %s\n", $$1, $$2}'

update-image-hashes: ## Mettre à jour automatiquement les hashes des images depuis internet
	@command -v python3 >/dev/null 2>&1 || (echo "❌ python3 requis" && exit 1)
	@command -v kustomize >/dev/null 2>&1 || (echo "❌ kustomize requis" && exit 1)
	@echo "🌐 Résolution des digests depuis les registries..."
	@KOMGA_DIGEST=$$(python3 scripts/get-image-digest.py $(KOMGA_IMAGE_NAME):$(KOMGA_IMAGE_TAG)); \
	echo "  - $(KOMGA_IMAGE_NAME):$(KOMGA_IMAGE_TAG) => $$KOMGA_DIGEST"; \
	echo "🔄 Mise à jour de k8s/base/kustomization.yaml..."; \
	cd k8s/base && kustomize edit set image \
		$(KOMGA_IMAGE_NAME)=$(KOMGA_IMAGE_NAME)@$$KOMGA_DIGEST
	@echo "✓ Digests mis à jour"

validate: ## Valider la syntaxe des manifests
	@kubectl kustomize $(OVERLAY) | kubectl apply --dry-run=client -f - > /dev/null
	@echo "✓ Syntaxe valide"

diff: ## Afficher les différences avec le cluster
	kubectl diff -k $(OVERLAY) || true

status: ## Afficher l'état du déploiement
	@kubectl get all,pvc,ingressroute -n $(NAMESPACE) 2>/dev/null || echo "Namespace $(NAMESPACE) n'existe pas"

logs: ## Afficher les logs Komga
	kubectl logs -n $(NAMESPACE) -l app=komga --tail=100 -f

restart: ## Redémarrer les déploiements
	kubectl rollout restart deployment/komga -n $(NAMESPACE)

describe: ## Décrire les pods Komga
	kubectl describe pod -n $(NAMESPACE) -l app=komga

events: ## Afficher les événements récents
	kubectl get events -n $(NAMESPACE) --sort-by='.lastTimestamp'

port-forward: ## Port-forward vers Komga (http://localhost:25600)
	kubectl port-forward -n $(NAMESPACE) svc/komga 25600:25600

watch: ## Surveiller les ressources
	watch kubectl get all,pvc -n $(NAMESPACE)

setup-rclone: ## Configurer la synchronisation rclone Google Drive
	@./setup-rclone-sync.sh

sync-comics-manual: ## Lancer manuellement la synchronisation Google Drive
	kubectl create job --from=cronjob/komga-comics-sync komga-sync-manual-$$(date +%s) -n $(NAMESPACE) || true
	@echo "📋 Voir les logs avec: make logs-sync"

logs-sync: ## Afficher les logs de synchronisation
	kubectl logs -n $(NAMESPACE) -l app=komga-sync --tail=100 -f

status-sync: ## Afficher l'état de la synchronisation
	@kubectl get cronjob komga-comics-sync -n $(NAMESPACE) 2>/dev/null || echo "CronJob non déployé"
	@kubectl get jobs -n $(NAMESPACE) -l app=komga-sync --sort-by=.metadata.creationTimestamp 2>/dev/null || echo "Aucun job trouvé"

sync-local-to-gdrive: ## Sync manuel Local => Google Drive (Job Kubernetes)
	@JOB_NAME=$$(kubectl create -f k8s/jobs/sync-local-to-gdrive-job.yaml -o jsonpath='{.metadata.name}'); \
	echo "📋 Job créé: $$JOB_NAME (timeout: 1h)"; \
	kubectl -n $(NAMESPACE) wait --for=condition=complete --timeout=1h job/$$JOB_NAME; \
	echo "📜 Dernières lignes de logs ($$JOB_NAME):"; \
	kubectl -n $(NAMESPACE) logs job/$$JOB_NAME --tail=200

sync-gdrive-to-local: ## Sync manuel Google Drive => Local
	@JOB_NAME=$$(kubectl create -f k8s/jobs/sync-gdrive-to-local-job.yaml -o jsonpath='{.metadata.name}'); \
	echo "📋 Job créé: $$JOB_NAME (timeout: 1h)"; \
	kubectl -n $(NAMESPACE) wait --for=condition=complete --timeout=1h job/$$JOB_NAME; \
	echo "📜 Dernières lignes de logs ($$JOB_NAME):"; \
	kubectl -n $(NAMESPACE) logs job/$$JOB_NAME --tail=200

apply: ## Déployer manuellement (fallback hors GitOps)
	kubectl apply -k $(OVERLAY)

delete: ## Supprimer le déploiement
	@read -p "Supprimer le déploiement prod ? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		kubectl delete -k $(OVERLAY); \
	fi

clean: ## Nettoyer les fichiers temporaires
	rm -f generated-manifests*.yaml

# Aliases
check-prod: validate
apply-prod: apply
delete-prod: delete
status-prod: status
logs-prod: logs
restart-prod: restart
describe-prod: describe
events-prod: events
diff-prod: diff
port-forward-prod: port-forward
watch-prod: watch
