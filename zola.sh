#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZOLA_VERSION="${ZOLA_VERSION:-v0.23.6}"
ZOLA_IMAGE="ghcr.io/getzola/zola:${ZOLA_VERSION}"
THEME_REPO="https://github.com/en9inerd/zola-hacker.git"
THEME_DIR="${SCRIPT_DIR}/themes/hacker"

usage() {
  cat <<EOF
Uso: ./zola.sh <comando> [opções]

Comandos disponíveis (executados em container Podman com ${ZOLA_IMAGE}):
  build [args...]       Gera o site estático em ./public
  serve [porta]         Inicia servidor local com live-reload (padrão: porta 1111)
  check [args...]       Valida links, templates e front matter sem gerar build final
  theme-update          Baixa ou atualiza o tema Hacker em ./themes/hacker
  clean                 Remove o diretório ./public gerado
  help                  Mostra esta ajuda
  <subcomando> [...]    Repassa qualquer outro comando diretamente ao Zola

Variáveis de ambiente opcionais:
  ZOLA_VERSION          Versão da imagem do Zola (padrão: ${ZOLA_VERSION})
EOF
}

ensure_podman() {
  if ! command -v podman >/dev/null 2>&1; then
    echo "Erro: 'podman' não encontrado no PATH." >&2
    exit 1
  fi

  # No macOS/Windows, garante que a VM do Podman esteja ativa
  if [[ "$(uname -s)" == "Darwin" ]]; then
    if ! podman info >/dev/null 2>&1; then
      echo "Iniciando Podman machine..."
      podman machine start
    fi
  fi
}

ensure_theme() {
  if [[ ! -d "${THEME_DIR}" ]]; then
    echo "Baixando tema Zola Hacker em ${THEME_DIR}..."
    mkdir -p "${SCRIPT_DIR}/themes"
    git clone --depth=1 "${THEME_REPO}" "${THEME_DIR}"
  fi
}

volume_flag() {
  if [[ "$(uname -s)" == "Linux" ]]; then
    echo "${SCRIPT_DIR}:/app:Z"
  else
    echo "${SCRIPT_DIR}:/app"
  fi
}

run_zola() {
  ensure_podman
  ensure_theme
  local mount_spec
  mount_spec="$(volume_flag)"
  podman run --rm \
    -v "${mount_spec}" \
    --workdir /app \
    "${ZOLA_IMAGE}" \
    "$@"
}

cmd="${1:-help}"
if [[ $# -gt 0 ]]; then
  shift
fi

case "${cmd}" in
  help|-h|--help)
    usage
    ;;
  build)
    run_zola build "$@"
    ;;
  check)
    run_zola check "$@"
    ;;
  serve)
    port="1111"
    if [[ $# -gt 0 && "${1}" =~ ^[0-9]+$ ]]; then
      port="${1}"
      shift
    fi
    ensure_podman
    ensure_theme
    mount_spec="$(volume_flag)"
    echo "Servindo site em http://localhost:${port} (Ctrl+C para encerrar)..."
    podman run --rm -it \
      -v "${mount_spec}" \
      --workdir /app \
      -p "${port}:1111" \
      "${ZOLA_IMAGE}" \
      serve --interface 0.0.0.0 --port 1111 --base-url "http://localhost:${port}" "$@"
    ;;
  theme-update)
    if [[ -d "${THEME_DIR}/.git" ]]; then
      git -C "${THEME_DIR}" pull --ff-only
    else
      rm -rf "${THEME_DIR}"
      ensure_theme
    fi
    ;;
  clean)
    rm -rf "${SCRIPT_DIR}/public"
    echo "Diretório ./public removido."
    ;;
  *)
    run_zola "${cmd}" "$@"
    ;;
esac
