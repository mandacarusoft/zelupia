#!/usr/bin/env bash
# Um processo foreground mantém a distribuição WSL viva enquanto o banco é usado.
# Serviços systemd sozinhos não impedem o WSL de encerrar por inatividade.
exec sleep infinity
