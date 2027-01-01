# Ray Core: tasks, actors, and the object store

Added: 2027-01-01
Topic: data-engineering/02-distributed-python
Status: to-review

[Data engineering roadmap](../README.md)

## Why stateless batch frameworks struggled with reinforcement learning and LLM serving

A team tries to run a distributed reinforcement-learning loop where 32 simulator environments continuously generate rollouts while 4 GPU workers update a neural network in memory. In a batch framework like Spark or Dask DataFrame, every step expects a static table or DAG, and keeping a 14 GB model weights object hot in GPU memory across thousands of asynchronous requests is awkward.

**Ray** was designed specifically for this: mixing **stateless parallel functions (tasks)** with **stateful long-lived workers (actors)** backed by a **zero-copy shared-memory object store**.

## What I learned

At its core, Ray is a lightweight distributed execution engine with a C++ backend and a minimal Python API. Nearly everything in the Ray ecosystem (`Ray Data`, `Ray Train`, `Ray Tune`, `Ray Serve`) is built on just **three primitives**: **Tasks**, **Actors**, and **Objects**.

### The three Ray Core primitives

| Primitive | How you define it | What it is | Typical use |
| --- | --- | --- | --- |
| **Task** | `@ray.remote` on a Python function | A **stateless** function executed asynchronously on any worker | Data preprocessing, Monte Carlo rollouts, parallel map/reduce |
| **Actor** | `@ray.remote` on a Python class | A **stateful** worker process that stays alive and holds state in RAM/GPU | Holding a loaded LLM/PyTorch model in GPU VRAM, game/physics simulators, parameter servers |
| **Object (`ObjectRef`)** | `ray.put(x)` or return value of a task/actor | An **immutable** value stored in Ray's distributed shared-memory object store (Plasma) | Sharing large NumPy arrays or model weights across workers on the same node with zero-copy reads |

### How Ray's architecture works

| Component | Role |
| --- | --- |
| **Head node** | Runs the **Global Control Store (GCS)** (cluster metadata, actor directory), the Ray Dashboard (`:8265`), and usually your driver script |
| **Worker nodes** | Run a local **Raylet** (local scheduler + shared-memory object store) and Python worker processes |
| **Plasma Object Store** | Shared-memory (`/dev/shm`) store on each node; multiple workers on the same node read large NumPy/Arrow arrays via zero-copy pointers without duplicating RAM |
| **Decentralized scheduling** | Unlike Dask's single central scheduler, each node's Raylet schedules local tasks itself, allowing Ray to handle tens of thousands of fine-grained tasks per second |

### Resource-aware scheduling (CPUs, GPUs, custom resources)

Ray lets you declare exact hardware needs per task or actor:
- `@ray.remote(num_cpus=4)` — reserve 4 CPUs for this task.
- `@ray.remote(num_gpus=1)` — reserve 1 GPU and automatically set `CUDA_VISIBLE_DEVICES` inside the worker so processes don't collide on GPU 0.
- `@ray.remote(num_gpus=0.5)` — pack two small inference actors onto the same physical GPU.

## Why it matters

- **Actors solve the "cold start" problem:** Loading a 20 GB model from disk once inside a GPU actor and calling `actor.predict.remote(batch)` thousands of times avoids reloading weights on every task.
- **Zero-copy shared memory:** Putting a 2 GB lookup table into `ray.put(table)` lets 32 worker processes on the same node read it without using 64 GB of RAM.
- **Same code from laptop to cluster:** `ray.init()` uses all cores on your laptop; `ray.init(address="auto")` connects to a 100-node Slurm or Kubernetes Ray cluster with zero code changes.

## Example or commands

### Tasks, Actors, `ray.put`, and `ray.wait` in one small script

```python
import time
import numpy as np
import ray

ray.init()  # Starts a local Ray instance on this machine

# 1. Put a large read-only array into the shared-memory object store once
big_matrix_ref = ray.put(np.ones((2000, 2000), dtype=np.float32))

# 2. Stateless Task: runs in parallel across CPU cores
@ray.remote(num_cpus=1)
def compute_chunk(matrix, scale):
    return float(np.sum(matrix) * scale)

# Launch 8 tasks asynchronously (returns ObjectRefs immediately, non-blocking)
refs = [compute_chunk.remote(big_matrix_ref, i) for i in range(1, 9)]

# Process results as they finish with ray.wait() instead of waiting for the slowest
pending = refs
while pending:
    done, pending = ray.wait(pending, num_returns=1)
    print("Task finished with:", ray.get(done[0]))

# 3. Stateful Actor: keeps state alive in memory across calls
@ray.remote(num_cpus=1)
class CounterActor:
    def __init__(self):
        self.count = 0

    def increment(self, n=1):
        self.count += n
        return self.count

counter = CounterActor.remote()
print("Actor counts:", ray.get([counter.increment.remote(5), counter.increment.remote(3)]))

ray.shutdown()
```

### Core Ray API calls to remember

| Call | What it does |
| --- | --- |
| `fn.remote(...)` | Schedules a task or actor method asynchronously and returns an `ObjectRef` immediately |
| `ray.get(ref_or_list)` | Blocks until the object(s) are ready and fetches them to the caller |
| `ray.wait(refs, num_returns=k)` | Returns `(ready_refs, remaining_refs)` as soon as `k` tasks finish—essential for pipelining and backpressure |
| `ray.put(obj)` | Explicitly stores a large object in shared memory once so many tasks can reuse its `ObjectRef` |

## Verification

Not yet run on this host (`ray` is not installed globally). Install in a local virtual environment (`pip install "ray[default]"`) and run the script above to verify tasks, actors, and the Ray Dashboard at `http://localhost:8265`.

## Gotchas and follow-up

- **Never call `ray.get()` inside a loop of `.remote()` calls:** Writing `[ray.get(f.remote(i)) for i in range(100)]` executes sequentially! Launch all `.remote()` calls first, then call `ray.get(refs)` once at the end.
- **Passing huge objects directly into `.remote(big_array)`:** Calling `f.remote(big_array)` 100 times serializes `big_array` into the object store 100 times. Call `ref = ray.put(big_array)` once and pass `ref` instead.
- **Shared memory (`/dev/shm`) limits in Docker:** Docker defaults `/dev/shm` to 64 MB, which causes Ray's Plasma object store to spill to disk or crash. Always launch Ray containers with `--shm-size=10g` (or appropriate RAM size).
- [ ] Run the script above in a local `venv` and inspect the Ray Dashboard at `http://localhost:8265`.
- [ ] Next: [Ray for AI/ML: Ray Data, Ray Train, Ray Tune, and Ray Serve](ray-for-ai-ml.md).

## Sources and related notes

- Ray Core documentation & anti-patterns: <https://docs.ray.io/en/latest/ray-core/walkthrough.html>
- Related: [Big Data and AI frameworks vs. HPC](../01-foundations/big-data-vs-hpc-spark-dask-ray.md), [Dask fundamentals](dask-fundamentals.md)
