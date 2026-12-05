#!/usr/bin/env bash
# Puxa a última versão do jogo e reinicia o servidor (notebook ou VPS).
set -euo pipefail
APP_DIR=/opt/threads
git -C "$APP_DIR/repo" fetch --tags origin
git -C "$APP_DIR/repo" reset --hard origin/main && git -C "$APP_DIR/repo" clean -fdq
git -C "$APP_DIR/repo" describe --tags --exact-match > "$APP_DIR/build_id" 2>/dev/null || echo dev > "$APP_DIR/build_id"
# duas passadas: a 1ª registra class_name novos, a 2ª compila os scripts que os usam
"$APP_DIR/bin/godot" --headless --path "$APP_DIR/repo/game" --import || true
"$APP_DIR/bin/godot" --headless --path "$APP_DIR/repo/game" --import || true
systemctl restart threads-server
# o painel também pode ter mudado; reinicia depois de alguns segundos (não corta a resposta do botão Atualizar)
systemctl is-enabled --quiet threads-dashboard 2>/dev/null && systemd-run --quiet --on-active=4 systemctl restart threads-dashboard || true
systemctl --no-pager status threads-server | head -5
