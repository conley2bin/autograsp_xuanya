# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Autograsp Xuanya** - ROS 2-based robotic arm control system for the Alicia Duo 6-axis arm with automatic object grasping capabilities.

### Core Components
- **Alicia_duo_sdk/** - Standalone Python SDK for arm control via serial communication (9 physical servos mapped to 6 logical joints)
- **xuanya/** - ROS 2 Humble application implementing automatic grasping workflow with workspace validation

## Common Development Commands

### Build and Run

```bash
# Docker deployment (recommended)
./build.sh                    # Build Docker container with proxy settings
./run.sh                      # Run full grasping system

# Local development setup
conda create -n alicia_duo_sdk python=3.8
conda activate alicia_duo_sdk
conda install -c conda-forge python-orocos-kdl  # CRITICAL: Must use conda, not pip
pip install -r Alicia_duo_sdk/requirements.txt
pip install -e Alicia_duo_sdk/  # Install SDK in development mode

# Run individual ROS nodes
python3 xuanya/chassis_related/graspable_chassis_stop.py  # Start workspace monitor first
python3 xuanya/auto_grasp.py                             # Main grasping node

# Test without camera (simulated objects)
python3 xuanya/pub_sim/grasp_object_pub.py &
python3 xuanya/auto_grasp.py

# SDK examples and testing
cd Alicia_duo_sdk/examples
python3 read_angles.py           # Test serial connection
python3 arm_movement.py          # Test joint control
python3 gripper_control.py       # Test gripper
python3 teaching_mode.py         # Enable free-drive mode
python3 repeatability_test.py    # Motion repeatability test

# Workspace visualization
python3 xuanya/workspace_analysis/workspace_config_show.py
# Generates: plots in workspace_config_show/, workspace_config_analysis_report.txt

# Kinematics testing
cd Alicia_duo_sdk
python3 test_ik_fk_view.py      # Interactive FK/IK visualization
```

### Critical Setup Requirements

- **PyKDL**: MUST install via conda: `conda install -c conda-forge python-orocos-kdl` (pip installation will fail)
- **Serial Permissions**: Linux users add to dialout: `sudo usermod -a -G dialout $USER` then re-login
- **Port Auto-Detection**: SDK automatically finds port, manual specification optional
- **macOS Support**: Baud rate automatically adjusts to 1000000 for cu.usbserial ports

## Architecture Overview

### Serial Communication Protocol

Binary frame format implemented in `data_parser.py`:
```
[HEADER(0xAA)] [CMD_ID] [LENGTH] [DATA...] [CHECKSUM] [FOOTER(0xFF)]
```

Command IDs:
- `0x02`: Gripper control and feedback
- `0x03`: Zero position calibration
- `0x04`: Joint angle control and feedback
- `0x06`: Multi-arm synchronized control
- `0x13`: Torque enable/disable

The SDK maintains an internal update thread for continuous state monitoring (non-blocking).

### ROS 2 Message Flow

```
camera/target_object (String/JSON) → AutoGraspSystem → Position Stability Check
                                           ↓
                                    Workspace Validation
                                           ↓
                                    Grasp Task Thread → ArmController (SDK)
```

**Topics:**
- Subscribe: `camera/target_object` - Object detections (JSON with position, label, timestamp)
- Subscribe: `xuanya/graspable_chassis_stop` - Bool indicating if object in valid workspace
- Implicit publish: Workspace status for coordination

### Coordinate System and Transformations

1. **Camera Frame → Base Frame**: Quaternion-based transformation in `transform_camera_to_base()`
2. **Gripper Offset**: Compensation vector `[0.0, 0.0, 0.015]` for end-effector accuracy
3. **Kinematics**: PyKDL-based FK/IK with URDF model (`urdf/Alicia_duo.urdf`)

### Workspace Definition

37 discrete height intervals with polar constraints (`workspace_config.yaml`):
- **Z-axis range**: -0.40m to 0.71m
- **Max horizontal reach**: 0.56m (varies by height)
- **Sphere exclusion**: r=0.18m from origin (self-collision avoidance)
- **Rectangular exclusion**: Chassis protection zone
- **Validation**: `graspable_chassis_stop.py` continuously monitors object positions

### Threading Architecture

- **SDK**: Dedicated update thread polls arm state continuously
- **ROS Node**: Separate grasp execution thread prevents blocking
- **Thread Safety**: Locks protect shared state (object positions, arm state)
- **Position Stability**: 0.1s stability window with 0.02m tolerance before grasping

## Key Implementation Details

### ArmController API (controller.py)

```python
# Initialization (auto-detects port if empty string)
controller = ArmController(port="", baudrate=921600, debug_mode=False)
controller.connect()

# State reading
joint_state = controller.read_joint_state()
# Returns: JointState(angles[6], gripper, timestamp, button1, button2)

# Motion control (all angles in radians)
controller.set_joint_angles([j1, j2, j3, j4, j5, j6])
controller.set_gripper(angle)  # 0=closed, larger=open

# Kinematics
pos, quat = controller.forward_kinematics_alicia_duo(joint_angles)
joint_angles = controller.inverse_kinematics_alicia_duo(pos, quat, joint_hint)

# Torque control
controller.set_torque_enable(True)  # Lock position
controller.set_torque_enable(False) # Free-drive mode
```

### Grasping Workflow (auto_grasp.py)

1. **Object Reception**: `object_callback()` receives JSON from camera topic
2. **Stability Check**: `check_position_stability()` - 0.1s window, 0.02m tolerance
3. **Workspace Validation**: Query `graspable_chassis_stop` service
4. **Grasp Execution** (in separate thread):
   - Move to pre-grasp (0.1m above target)
   - Open gripper fully
   - Descend to grasp position
   - Close gripper
   - Lift to safe height
   - Move to release position
   - Open gripper to release
   - Return to default pose

### Configuration Files

**grasp_object_config.yaml:**
```yaml
grasp_objects: ['Red', 'Orange', 'Yellow', 'Green', 'Blue', 'Purple']
object_position_stability_required_time: 0.1  # seconds
object_position_stability_tolerance: 0.02     # meters
timestamp_timeout: 2.0                        # discard stale messages
pregrasp_height: 0.1                         # approach from above
gripper_offset: [0.0, 0.0, 0.015]            # end-effector compensation

camera_pose:
  position: [0.085, 0.0, 0.02]
  orientation: [0.5, -0.5, 0.5, -0.5]        # quaternion [x,y,z,w]

default_joint_position: [0.0, 0.0, -1.2217, 0.0, -1.2217, 0.0]
release_position: [0.2, 0.25, 0.0]           # where to drop objects
```

**workspace_config.yaml:**
- 37 height intervals each with `polar_radius` constraint
- Soft limits for safety (sphere and rectangular exclusions)
- Used by `graspable_chassis_stop.py` for real-time validation

## Debugging and Testing

```bash
# Enable debug output for serial communication
controller = ArmController(debug_mode=True)

# Monitor serial frames in real-time
cd Alicia_duo_sdk/examples
python3 read_angles.py  # Shows continuous joint state updates

# Test grasping without camera
python3 xuanya/pub_sim/grasp_object_pub.py &  # Publishes fake objects
python3 xuanya/auto_grasp.py                  # Will attempt to grasp

# Analyze workspace reachability
python3 xuanya/workspace_analysis/workspace_config_show.py
# Check generated plots and workspace_config_analysis_report.txt

# Validate kinematics
cd Alicia_duo_sdk
python3 test_ik_fk_view.py  # Interactive visualization
```

## Common Issues and Solutions

1. **Serial Port Not Found**
   - Check USB connection: `ls /dev/ttyUSB* /dev/ttyACM*`
   - Verify permissions: `groups | grep dialout`
   - Try manual port specification if auto-detection fails

2. **PyKDL Import Error**
   - MUST use conda-forge: `conda install -c conda-forge python-orocos-kdl`
   - pip installation will NOT work due to binary dependencies

3. **Docker PyKDL Missing**
   - Current Dockerfile doesn't include PyKDL
   - Install manually in container or use local development

4. **Workspace Violations**
   - Object outside reachable space
   - Check `workspace_config.yaml` limits
   - Use visualization tool to verify

5. **IK Solver Failures**
   - Target may be unreachable
   - Try different `joint_hint` initial guess
   - Verify target within workspace bounds

6. **Gripper Not Responding**
   - Check gripper servo ID mapping in controller
   - Verify command ID 0x02 frames being sent
   - Test with `gripper_control.py` example

## Code Organization and Style

- **Language Mix**: Chinese comments/docs for arm-specific terms, English for general code
- **Error Handling**: Fail-fast approach, no silent failures
- **Logging**: Structured via Python logging module, `debug_mode` flag for verbose output
- **Type Hints**: Used in function signatures throughout
- **Frame Validation**: Checksums verified on all serial communications
- **Constants**: Command IDs and protocol details in data_parser.py

## Important File References

| Component | Location | Purpose |
|-----------|----------|---------|
| Main Controller | `Alicia_duo_sdk/alicia_duo_sdk/controller.py` | Core arm control, FK/IK |
| Serial Protocol | `Alicia_duo_sdk/alicia_duo_sdk/data_parser.py` | Binary frame parsing |
| Serial Comm | `Alicia_duo_sdk/alicia_duo_sdk/serial_comm.py` | Port management |
| ROS Grasping | `xuanya/auto_grasp.py` | Main application logic |
| Workspace Monitor | `xuanya/chassis_related/graspable_chassis_stop.py` | Reachability validation |
| Test Publisher | `xuanya/pub_sim/grasp_object_pub.py` | Camera simulation |
| Workspace Config | `xuanya/config/workspace_config.yaml` | Reachability limits |
| Grasp Config | `xuanya/config/grasp_object_config.yaml` | Grasping parameters |
| URDF Model | `Alicia_duo_sdk/urdf/Alicia_duo.urdf` | Kinematics definition |
| Docker Config | `Dockerfile` (root directory) | Container setup |
| Entry Point | `xuanya/entrypoint.sh` | Docker startup script |