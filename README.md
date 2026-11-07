# Komga Kubernetes GitOps

Déploiement Kubernetes pour [Komga](https://komga.org/) (serveur de bandes dessinées, mangas, comics et ebooks).

## 🚀 Fonctionnalités

- **Komga** : Image officielle `ghcr.io/gotson/komga` avec digest épinglé
- **Stockage Longhorn** :
  - `komga-config` (10Gi RWO) monté sur `/config`
  - `komga-data` (60Gi RWX) monté sur `/data`
- **Exposition réseau** :
  - WAN HTTPS : Protégé par BunkerWeb WAF + Traefik Let's Encrypt (déclaré via IngressRoute et ArgoCD)
  - LAN HTTP : `http://komga.local`
- **Synchronisation Google Drive** :
  - Synchronisation via `rclone` (`Gdrive:/Comics` <-> `/data`)
  - CronJob automatique quotidien (`0 6 * * *`)
  - Jobs Kubernetes pour synchronisation manuelle à la demande
- **Mises à jour automatiques** :
  - GitHub Action quotidienne (`0 2 * * *`) pour mettre à jour les digests d'images de manière déclarative

## 📦 Commandes Make

```bash
make validate              # Valider les manifests Kustomize
make update-image-hashes   # Mettre à jour les digests d'images
make setup-rclone          # Configurer le secret rclone-config
make sync-comics-manual    # Lancer le job de synchronisation
make status                # Voir l'état des pods, PVCs et ingressroutes
```

## 🔐 Gestion des secrets

Ce dépôt public ne contient aucun secret ni nom de domaine privé.
Le secret `rclone-config` doit être créé sur le cluster via `./setup-rclone-sync.sh`.
Le nom de domaine de production et les préférences d'affinité sont injectés au niveau du déploiement GitOps (ArgoCD).
