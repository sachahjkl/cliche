type: Changed

**Release the GPU device at rest**: when no window is shown for 30 seconds, Cliche releases its graphics device and frees editor and overlay VRAM; the device wakes during the next capture and recreates all textures cleanly. On NVIDIA Linux, this stops the driver's idle wakeups while Cliche waits in the notification area.
