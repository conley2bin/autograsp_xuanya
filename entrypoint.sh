#!/bin/bash

# Fail fast
set -e

source /opt/ros/humble/setup.bash
cd /workspace/xuanya

# Start both nodes - let them crash if they fail (fail fast)
python3 chassis_related/graspable_chassis_stop.py &
python3 auto_grasp.py &

# Wait for all background processes
wait