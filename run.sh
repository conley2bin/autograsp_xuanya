#!/bin/bash

# Minimal run script - fail fast principle

# Find serial port or use provided one
SERIAL_PORT=${1:-$(ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null | head -n1)}

if [ -z "$SERIAL_PORT" ]; then
    echo "No serial port found. Running without device."
    DEVICE_ARG=""
else
    echo "Using serial port: $SERIAL_PORT"
    DEVICE_ARG="--device=$SERIAL_PORT"
fi

# Run container
docker run \
    --rm -it \
    --name autograsp_xuanya \
    $DEVICE_ARG \
    --ipc host \
    --network host \
    autograsp_xuanya \
    # --privileged \