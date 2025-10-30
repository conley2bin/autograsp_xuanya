# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Autograsp Xuanya** - ROS 2-based robotic arm control system for the Alicia Duo 6-axis arm with automatic object grasping capabilities.

### Core Components
- **Alicia_duo_sdk/** - Standalone Python SDK for arm control via serial communication (9 physical servos mapped to 6 logical joints)
- **xuanya/** - ROS 2 Humble application implementing automatic grasping workflow with workspace validation

### Key Technologies
- **ROS Version**: ROS 2 Humble
- **Language**: Python 3.8+
- **Kinematics**: PyKDL (Python-orocos-kdl)
- **Deployment**: Docker containerized

## Common Development Commands

### Environment Setup

```bash
# Create conda environment with PyKDL (CRITICAL: Must use conda for PyKDL, not pip)
conda create -n alicia_duo_sdk python=3.8
conda activate alicia_duo_sdk
conda install -c conda-forge python-orocos-kdl  # REQUIRED: pip install will fail
pip install -r Alicia_duo_sdk/requirements.txt
pip install -e Alicia_duo_sdk/

# Linux serial permissions
sudo usermod -a -G dialout $USER  # Then re-login
```

### Build and Run

```bash
# Docker deployment (recommended)
./build.sh                    # Build Docker container
./build.sh --proxy           # Build with proxy settings
./run.sh                     # Auto-detect serial port
./run.sh /dev/ttyUSB0       # Specify serial port

# Run ROS 2 nodes locally
python3 xuanya/chassis_related/graspable_chassis_stop.py  # Start workspace monitor first
python3 xuanya/auto_grasp.py                             # Main grasping node

# Test without camera (simulated objects)
python3 xuanya/pub_sim/grasp_object_pub.py &
python3 xuanya/auto_grasp.py
```

### Testing and Debugging

```bash
# SDK testing
cd Alicia_duo_sdk/examples
python3 read_angles.py           # Test serial connection
python3 gripper_control.py       # Test gripper control
python3 teaching_mode.py         # Enable free-drive mode

# Workspace visualization and analysis
python3 xuanya/workspace_analysis/workspace_config_show.py
# Generates: plots in workspace_config_show/, workspace_config_analysis_report.txt

# Kinematics testing
cd Alicia_duo_sdk
python3 test_ik_fk_view.py      # Interactive FK/IK visualization
```

## High-Level Architecture

### Key Files and Responsibilities

**SDK Core** (`Alicia_duo_sdk/alicia_duo_sdk/`):
- `controller.py`: Main ArmController class with FK/IK, control methods
- `serial_comm.py`: Serial port discovery, frame sending/receiving
- `data_parser.py`: Binary frame parsing, JointState management

**ROS 2 Application** (`xuanya/`):
- `auto_grasp.py`: Main grasping system with stability checking
- `chassis_related/graspable_chassis_stop.py`: Workspace boundary validation
- `pub_sim/grasp_object_pub.py`: Simulated object publisher for testing

### Serial Communication Protocol
Binary frame format: `[HEADER(0xAA)] [CMD_ID] [LENGTH] [DATA...] [CHECKSUM] [FOOTER(0xFF)]`

Key command IDs:
- `0x02`: Gripper control
- `0x04`: Joint angle control/feedback
- `0x13`: Torque enable/disable
- `0x03`: Zero calibration
- `0xEE`: Error feedback

The SDK maintains a non-blocking update thread for continuous state monitoring.

### ROS 2 Topics

**Subscribed**:
- `camera/target_object` (String): JSON with object position and timestamp
- `xuanya/graspable_chassis_stop` (Bool): Signal to stop chassis motion

**Published** (by workspace monitor):
- `xuanya/graspable_chassis_stop` (Bool): True if object in workspace

### ROS 2 Message Flow
```
camera/target_object → AutoGraspSystem → Position Stability Check
                            ↓
                     Workspace Validation
                            ↓
                     Grasp Execution Thread → ArmController
```

### Servo to Joint Mapping
The robot has 9 physical servos mapped to 6 logical joints:
- Servos 1,2 → Joint 1 (duplicated)
- Servos 3,4 → Joint 2 (one reversed)
- Servo 5 → Joint 3
- Servo 6 → Joint 4
- Servos 7,8 → Joint 5 (one reversed)
- Servo 9 → Joint 6

### Threading Architecture
- **SDK Level**: Dedicated update thread polls arm state continuously (10ms intervals)
- **ROS Level**: Separate grasp execution thread prevents blocking main ROS callbacks
- **Position Stability**: 0.3s window with 0.02m tolerance before grasping
- **Workspace Monitor**: Timer-based 50Hz publishing rate

### Workspace Constraints
- 37 discrete height intervals with polar radius constraints
- Sphere exclusion: r=0.18m from origin (self-collision)
- Rectangular exclusion: Chassis protection zone
- Real-time validation by `graspable_chassis_stop.py`

### Coordinate Transformations
1. Camera frame → Base frame (quaternion-based)
2. Gripper offset compensation: `[0.0, 0.0, 0.015]`
3. Kinematics: PyKDL with URDF model

## Critical Configuration Files

- `xuanya/config/workspace_config.yaml` - Reachability constraints for 37 height levels
- `xuanya/config/grasp_object_config.yaml` - Grasping parameters and camera calibration
- `Alicia_duo_sdk/urdf/Alicia_duo.urdf` - Robot kinematics definition

## Key Implementation Patterns

### ArmController Usage
```python
# Initialize (auto-detects port if empty)
controller = ArmController(port="", baudrate=921600)
controller.connect()

# Read state
joint_state = controller.read_joint_state()  # Returns angles[6], gripper, timestamp

# Control
controller.set_joint_angles([j1, j2, j3, j4, j5, j6])  # Radians
controller.set_gripper(angle)  # 0=closed, larger=open
controller.set_torque_enable(True/False)  # Lock/free-drive

# Kinematics
pos, quat = controller.forward_kinematics_alicia_duo(angles)
angles = controller.inverse_kinematics_alicia_duo(pos, quat, joint_hint)
```

### Grasping Workflow
1. Receive object from `camera/target_object` topic (JSON format)
2. Check position stability (0.3s window, 0.02m tolerance)
3. Transform from camera frame to base frame using quaternion rotation
4. Validate workspace constraints (37 height intervals)
5. Execute grasp in separate thread:
   - Move to pre-grasp position (0.1m above target)
   - Open gripper
   - Descend to grasp position
   - Close gripper
   - Lift object
   - Move to release position
   - Open gripper
   - Return to default position

## Common Issues

1. **PyKDL Import Error**: Must use conda-forge installation, not pip
2. **Serial Port Not Found**: Check USB connection and dialout group membership
3. **IK Solver Failures**: Target may be outside workspace bounds
4. **Docker PyKDL Missing**: Use `python3-pykdl` Debian package in Dockerfile
5. **Position Not Stable**: Object moving or tolerance too strict - adjust `object_position_stability_required_time`