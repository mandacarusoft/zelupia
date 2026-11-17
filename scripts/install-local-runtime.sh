#!/usr/bin/env bash
set -euo pipefail
# Executado somente com autorização explícita de instalação do usuário.
if ! command -v docker >/dev/null; then
  if dpkg-query -W -f='${Status}' docker.io containerd runc 2>/dev/null | grep -q 'install ok installed'; then
    echo 'Pacotes de containers existentes detectados. Revisar antes de instalar Docker CE.' >&2
    exit 1
  fi
  apt-get update
  apt-get install -y ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  . /etc/os-release
  printf 'Types: deb\nURIs: https://download.docker.com/linux/ubuntu\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/docker.asc\n' "$VERSION_CODENAME" "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/docker.sources
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl start docker
docker version --format 'Docker client={{.Client.Version}} server={{.Server.Version}}'
mkdir -p .tools
version=3.2.0
if [ ! -x .tools/supabase ]; then
  if [ ! -f .tools/supabase.tar.gz ]; then
    curl -fsSL --retry 2 "https://github.com/supabase/cli/releases/download/v${version}/supabase_${version}_linux_amd64.tar.gz" -o .tools/supabase.tar.gz
  fi
  curl -fsSL --retry 2 "https://github.com/supabase/cli/releases/download/v${version}/checksums.txt" -o .tools/checksums.txt
  (cd .tools && expected=$(grep " supabase_${version}_linux_amd64.tar.gz$" checksums.txt | cut -d ' ' -f 1) && test -n "$expected" && printf '%s  supabase.tar.gz\n' "$expected" | sha256sum -c -)
  tar -xzf .tools/supabase.tar.gz -C .tools supabase
fi
.tools/supabase --version
