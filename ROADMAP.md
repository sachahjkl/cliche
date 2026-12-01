# Roadmap

## Now

- **Release the GPU at rest**: when no window is shown for some seconds, Cliche releases its graphics device and makes it again
  at the next capture. On NVIDIA, the driver's thread then stops its ~100 wakes per second while Cliche waits in the
  notification area. This waits for `render.rest` in gui_toolkit.

## Next

## Later
