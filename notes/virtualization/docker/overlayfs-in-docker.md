# OverlayFS in Docker

- Added: 2026-12-22
- Topic: Virtualization and containers / Docker
- Status: to-review

## Why it matters

Suppose a service starts slowly after deployment, and each new replica uses an extra 200 MB of disk. The image contains a 200 MB cache file, and the entrypoint appends one byte to it. On an OverlayFS-backed container, that first write can copy the entire file into the replica’s writable layer. Each replica can end up with its own copy. This is **copy-up**.

## What I learned

OverlayFS is a Linux filesystem that presents several directories as one. Docker can share read-only image layers across containers and give each container its own writable layer. [Linux kernel OverlayFS documentation](https://docs.kernel.org/filesystems/overlayfs.html)

| Part | What it does |
| --- | --- |
| `lowerdir` | Holds the read-only layers. With multiple lower directories, the leftmost entry in the mount option has the highest priority. |
| `upperdir` | Holds new files and changes to existing files. Its files take precedence over matching lower files. |
| `workdir` | Gives the kernel a scratch directory. It starts empty and lives on the same filesystem as `upperdir`. |
| Merged mount | Presents the union to the container as its root filesystem. Directory entries from different layers can appear together. |

| What the process does | What OverlayFS does |
| --- | --- |
| Reads a file that exists only in the image | Serves it from a lower layer. |
| Appends to a file that exists only in the image | Copies the file up and appends to the upper copy. Later writes in the same container use that copy. |
| Removes a file that exists only in the image | Records a **whiteout** in the upper layer. The file disappears from the merged view while its bytes stay in the image. |
| Writes under a volume or bind mount | Writes to the mounted storage at that path, bypassing the container’s writable layer. |

Removing a file in a later Dockerfile step can likewise leave its bytes in an earlier image layer. Keep temporary build files within a single `RUN` step that also removes them, or use a multi-stage build that copies only the artifacts you need. [Docker storage drivers](https://docs.docker.com/engine/storage/drivers/)

## Identify the backend

Run these on the Linux Docker host. For a remote Docker context, the paths reported by Docker belong to the daemon host.

```bash
docker version --format '{{.Server.Version}}'
docker info --format 'Driver={{.Driver}} Status={{json .DriverStatus}} Root={{.DockerRootDir}}'
```

| What you see | What it tells you |
| --- | --- |
| `Driver=overlay2` | Docker uses its classic `overlay2` storage driver. |
| `Driver=overlayfs` and `io.containerd.snapshotter.v1` in the status | Docker uses the containerd image store with its OverlayFS snapshotter. Fresh Docker Engine 29.0 or later installations default to the containerd image store. Upgraded hosts can still use the classic driver. |
| `Driver=fuse-overlayfs` | Docker uses the FUSE implementation, which you may encounter on rootless hosts. |

Both `overlay2` and the `overlayfs` snapshotter use Linux OverlayFS. The storage paths depend on the backend and daemon configuration. With a default rootful setup, classic `overlay2` keeps its data under `/var/lib/docker`, while the containerd image store typically keeps images and snapshots under `/var/lib/containerd`. [Docker containerd image store](https://docs.docker.com/engine/storage/containerd/), [Docker daemon storage locations](https://docs.docker.com/engine/daemon/#daemon-data-directory)

## Lab on a Linux Docker host

Use a disposable Ubuntu 24.04 LTS VM with Docker Engine and an `overlay2` or `overlayfs` backend. The build pulls `alpine:3.22` if needed. The lab creates a small image, changes a file in one container, then starts a fresh container from the same image. A named volume holds a separate file that both containers can read.

```bash
(
  set -eu
  lab=$(mktemp -d /tmp/overlayfs-lab-XXXXXXXX)
  name=$(printf '%s' "${lab##*/}" | tr '[:upper:]' '[:lower:]')
  image="$name:local"
  volume="$name-data"
  cleanup() {
    docker rm -f "$name" >/dev/null 2>&1 || true
    docker volume rm "$volume" >/dev/null 2>&1 || true
    docker image rm "$image" >/dev/null 2>&1 || true
    rm -r -- "$lab"
  }
  trap cleanup EXIT

  cat > "$lab/Dockerfile" <<'DOCKERFILE'
FROM alpine:3.22
RUN mkdir /app && dd if=/dev/zero of=/app/cache.bin bs=1M count=16 && \
    printf 'image default\n' > /app/default.conf
DOCKERFILE

  docker build -t "$image" "$lab"
  docker run --name "$name" --mount "type=volume,src=$volume,dst=/data" \
    "$image" sh -ec '
      printf x >> /app/cache.bin
      rm /app/default.conf
      printf "saved in volume\n" > /data/state
      wc -c < /app/cache.bin
    '

  docker diff "$name"
  docker inspect --size --format 'Writable bytes={{.SizeRw}}' "$name"

  docker run --rm --mount "type=volume,src=$volume,dst=/data" \
    "$image" sh -ec '
      wc -c < /app/cache.bin
      cat /app/default.conf /data/state
    '
)
```

| Check | Expected result |
| --- | --- |
| First container’s file size | `16777217` bytes, which is 16 MiB plus one byte. |
| `docker diff` | Includes `C /app/cache.bin` and `D /app/default.conf`. Docker may also report changed parent directories. The volume write is outside the writable layer. |
| `SizeRw` | Roughly 16 MiB of writable-layer data from a one-byte append. The exact value depends on the backend’s accounting. Use host filesystem tools to check free space. |
| Fresh container | Prints `16777216`, `image default`, and `saved in volume`. The image files are fresh and the named volume carries forward the saved state. |

Stopping and starting the same container keeps its writable layer. Removing a container discards that layer. The named volume above survives container removal until the lab’s cleanup removes the volume. [Volumes in Docker](volumes-in-docker.md)

## Triage disk growth on a Docker host

```bash
docker system df -v
docker ps -a --size
docker diff CONTAINER
docker inspect --format '{{json .Mounts}}' CONTAINER
```

| Symptom | What to check next |
| --- | --- |
| New replicas have slow first writes and large writable layers | Use `docker diff` to find changed paths. Check whether the image ships large files at those paths. Put frequently written data on a volume and initialize it once if seeding is needed. |
| Data vanishes after redeploying | Compare `.Mounts` with the actual path the app writes. If the path lives in the writable layer, move the state to a named volume or appropriate external storage. |
| Host disk fills but writable layers are small | Check images, build cache, volumes, and container logs. Use `df -h` and `df -i` against the filesystem hosting the active storage backend to distinguish block exhaustion from inode exhaustion. |
| A container claims space even after a large image file is removed | Check whether the bytes live in a lower image layer. Rebuild the image without adding that file to an earlier layer. |

Use Docker commands to manage images, containers, and volumes. The daemon manages the contents of its storage directories. [Docker OverlayFS storage driver](https://docs.docker.com/engine/storage/drivers/overlayfs-driver/)

## Verification

The shell blocks were syntax-checked on Ubuntu 24.04.5 LTS. The Docker lab results above are expected output. The editing host had no Docker CLI or daemon available for a live run.
