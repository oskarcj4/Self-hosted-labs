#!/usr/bin/env bash
# Solución del Lab 23 (tests/test-lab.sh lo ejecuta como root dentro del contenedor).
set -e
rm -f /etc/sudoers.d/devops
id deploy >/dev/null 2>&1 || useradd -m -s /bin/bash deploy
echo 'deploy ALL=(ALL) NOPASSWD: /usr/bin/apt-get update' > /etc/sudoers.d/deploy
chmod 440 /etc/sudoers.d/deploy
visudo -c
