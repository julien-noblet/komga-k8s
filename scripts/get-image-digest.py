#!/usr/bin/env python3

import argparse
import base64
import json
import os
import re
import sys
import urllib.parse
import urllib.request
from typing import Dict, Tuple


ACCEPT_HEADER = ", ".join(
    [
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.docker.distribution.manifest.v2+json",
    ]
)


def parse_image_ref(image_ref: str) -> Tuple[str, str, str]:
    if "@" in image_ref:
        raise ValueError("Veuillez fournir une image avec tag (image:tag), pas un digest")

    image_part = image_ref
    tag = "latest"
    if ":" in image_ref:
        image_part, tag = image_ref.rsplit(":", 1)

    parts = image_part.split("/")
    explicit_registry = len(parts) > 1 and (
        "." in parts[0] or ":" in parts[0] or parts[0] == "localhost"
    )

    if explicit_registry:
        registry = parts[0]
        repository = "/".join(parts[1:])
    else:
        registry = "registry-1.docker.io"
        repository = image_part
        if "/" not in repository:
            repository = f"library/{repository}"

    if not repository:
        raise ValueError("Référence d'image invalide")

    return registry, repository, tag


def parse_www_authenticate(header_value: str) -> Tuple[str, Dict[str, str]]:
    scheme, params_str = header_value.split(" ", 1)
    params = dict(re.findall(r'(\w+)="([^"]*)"', params_str))
    return scheme, params


def validate_https_url(url: str) -> None:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or not parsed.netloc:
        raise ValueError(f"URL non autorisée (schéma https requis): {url}")


def get_bearer_token(realm: str, service: str = "", scope: str = "") -> str:
    query = {}
    if service:
        query["service"] = service
    if scope:
        query["scope"] = scope

    url = realm
    if query:
        url = f"{realm}?{urllib.parse.urlencode(query)}"

    validate_https_url(url)
    request = urllib.request.Request(url)

    username = os.getenv("REGISTRY_USERNAME", "")
    password = os.getenv("REGISTRY_PASSWORD", "")
    dockerhub_username = os.getenv("DOCKERHUB_USERNAME", "")
    dockerhub_token = os.getenv("DOCKERHUB_TOKEN", "")

    if "auth.docker.io" in realm and dockerhub_username and dockerhub_token:
        credentials = f"{dockerhub_username}:{dockerhub_token}".encode("utf-8")
        auth = base64.b64encode(credentials).decode("utf-8")
        request.add_header("Authorization", f"Basic {auth}")
    elif username and password:
        credentials = f"{username}:{password}".encode("utf-8")
        auth = base64.b64encode(credentials).decode("utf-8")
        request.add_header("Authorization", f"Basic {auth}")

    try:
        # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
        with urllib.request.urlopen(request) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        if error.code == 401:
            raise RuntimeError(
                "Accès refusé au token registry (401)."
                " Vérifiez les droits sur l'image, ou définissez DOCKERHUB_USERNAME/DOCKERHUB_TOKEN"
                " (ou REGISTRY_USERNAME/REGISTRY_PASSWORD)."
            ) from error
        raise

    token = payload.get("token") or payload.get("access_token")
    if not token:
        raise RuntimeError("Impossible de récupérer un token Bearer")
    return token


def request_manifest_headers(
    registry: str, repository: str, tag: str, token: str = ""
) -> urllib.response.addinfourl:
    manifest_url = f"https://{registry}/v2/{repository}/manifests/{tag}"
    validate_https_url(manifest_url)
    request = urllib.request.Request(manifest_url, method="HEAD")
    request.add_header("Accept", ACCEPT_HEADER)
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
    return urllib.request.urlopen(request)


def fetch_digest(image_ref: str) -> str:
    registry, repository, tag = parse_image_ref(image_ref)

    try:
        with request_manifest_headers(registry, repository, tag) as response:
            digest = response.headers.get("Docker-Content-Digest")
            if not digest:
                raise RuntimeError("Header Docker-Content-Digest manquant")
            return digest
    except urllib.error.HTTPError as error:
        if error.code != 401:
            raise RuntimeError(f"Erreur HTTP {error.code} sur {image_ref}") from error

        auth_header = error.headers.get("WWW-Authenticate")
        if not auth_header:
            raise RuntimeError("Authentification requise mais challenge absent") from error

        scheme, params = parse_www_authenticate(auth_header)
        if scheme.lower() != "bearer":
            raise RuntimeError(f"Schéma d'auth non supporté: {scheme}") from error

        realm = params.get("realm")
        if not realm:
            raise RuntimeError("Challenge Bearer invalide: realm absent") from error

        scope = params.get("scope") or f"repository:{repository}:pull"
        token = get_bearer_token(realm, params.get("service", ""), scope)

        try:
            with request_manifest_headers(registry, repository, tag, token=token) as response:
                digest = response.headers.get("Docker-Content-Digest")
                if not digest:
                    raise RuntimeError("Header Docker-Content-Digest manquant")
                return digest
        except urllib.error.HTTPError as token_error:
            if token_error.code == 401:
                raise RuntimeError(
                    f"Accès refusé à l'image {image_ref}. Elle est peut-être privée, inexistante,"
                    " ou nécessite des identifiants registry."
                ) from token_error
            raise RuntimeError(
                f"Erreur HTTP {token_error.code} après authentification sur {image_ref}"
            ) from token_error


def main() -> int:
    parser = argparse.ArgumentParser(description="Récupère le digest sha256 d'une image distante")
    parser.add_argument("image", help="Image au format repo/image:tag")
    args = parser.parse_args()

    try:
        digest = fetch_digest(args.image)
    except Exception as error:
        print(f"Erreur: {error}", file=sys.stderr)
        return 1

    print(digest)
    return 0


if __name__ == "__main__":
    sys.exit(main())
