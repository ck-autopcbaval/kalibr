#!/usr/bin/env bash
# Start (or reuse) the kalibr Basler container and open an interactive shell.
# Safe to run from multiple terminals — each call attaches via docker exec.
#
# Host repo is bind-mounted to /catkin_ws/src/kalibr so edits outside Docker
# are visible inside (and vice versa). Override with HOST_KALIBR=/path if needed.
set -euo pipefail

IMAGE="${IMAGE:-kalibr}"
NAME="${NAME:-kalibr_basler}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST_KALIBR="${HOST_KALIBR:-${SCRIPT_DIR}}"

xhost +local:root >/dev/null 2>&1 || true

shell_cmd='source /opt/ros/noetic/setup.bash && source /catkin_ws/devel/setup.bash && cd /catkin_ws && exec bash'

# Recreate if bind-mount or IPC mode is wrong (MIT-SHM OpenCV/GTK needs --ipc=host).
if docker ps -aq -f "name=^${NAME}$" | grep -q .; then
  need_recreate=0
  if ! docker inspect -f '{{range .Mounts}}{{println .Source}}{{end}}' "${NAME}" \
      | grep -Fxq "${HOST_KALIBR}"; then
    need_recreate=1
  fi
  ipc_mode="$(docker inspect -f '{{.HostConfig.IpcMode}}' "${NAME}" 2>/dev/null || true)"
  if [ "${ipc_mode}" != "host" ]; then
    need_recreate=1
  fi
  if [ "${need_recreate}" -eq 1 ]; then
    echo "Recreating ${NAME} (bind-mount / --ipc=host)"
    docker rm -f "${NAME}" >/dev/null
  fi
fi

if docker ps -q -f "name=^${NAME}$" | grep -q .; then
  : # already running
elif docker ps -aq -f "name=^${NAME}$" | grep -q .; then
  docker start "${NAME}" >/dev/null
else
  docker run -d \
    --name "${NAME}" \
    --privileged \
    --net=host \
    --ipc=host \
    --entrypoint /bin/bash \
    -e DISPLAY="${DISPLAY:-}" \
    -e QT_X11_NO_MITSHM=1 \
    -e KALIBR_MANUAL_FOCAL_LENGTH_INIT=1 \
    -v /tmp/.X11-unix:/tmp/.X11-unix \
    -v /dev/bus/usb:/dev/bus/usb \
    -v "${HOST_KALIBR}:/catkin_ws/src/kalibr" \
    "${IMAGE}" \
    -lc 'sleep infinity' >/dev/null
fi

exec docker exec -it \
  -e DISPLAY="${DISPLAY:-}" \
  -e QT_X11_NO_MITSHM=1 \
  "${NAME}" \
  /bin/bash -lc "${shell_cmd}"
