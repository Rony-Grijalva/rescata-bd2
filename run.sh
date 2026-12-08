#!/bin/sh
cd "$(dirname "$0")"
echo "RESCATA en http://localhost:8000  (Ctrl+C para cerrar)"
python3 backend/server.py
