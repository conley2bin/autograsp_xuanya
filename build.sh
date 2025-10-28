#!/bin/bash

# Minimal build script - fail fast principle
set -e

# Build with or without proxy
if [ "$1" == "--proxy" ]; then
    docker build . \
        --build-arg HTTP_PROXY=http://127.0.0.1:8118 \
        --build-arg HTTPS_PROXY=http://127.0.0.1:8118 \
        --network host \
        --build-arg CACHEBUST=$(date +%s) \
        -t autograsp_xuanya
else
    docker build . -t autograsp_xuanya
fi

echo "Build complete. Run with: ./run.sh [serial_port]"