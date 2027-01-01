# Ray for AI/ML: Ray Data, Ray Train, Ray Tune, and Ray Serve

Added: 2027-01-01
Topic: data-engineering/02-distributed-python
Status: to-review

[Data engineering roadmap](../README.md)

## Why an 8-GPU training job sat at 35% GPU utilization

A machine-learning team runs distributed PyTorch image training across 8 A100 GPUs. `nvidia-smi` shows the GPUs bouncing between 0% and 100% every few seconds—averaging only 35% utilization. The bottleneck isn't the GPUs; it's data loading and image decoding choking on CPU cores, plus a separate fragile stack of bash scripts for hyperparameter sweeps and model serving.

The **Ray AI libraries**—`Ray Data`, `Ray Train`, `Ray Tune`, and `Ray Serve`—solve these stages on one unified Python cluster so CPU preprocessing, multi-node GPU training, hyperparameter search, and inference all share the same infrastructure.

## What I learned

Rather than forcing every AI team to rebuild distributed data loaders, fault-tolerant PyTorch launchers, and autoscaling inference routers from Ray Core primitives, Ray ships four higher-level libraries that snap together.

### The four Ray AI libraries

| Library | What problem it solves | Replaces / complements | Key strength |
| --- | --- | --- | --- |
| **Ray Data** | Streaming data ingestion, preprocessing, and batch inference across CPUs and GPUs | PyTorch `DataLoader` (at multi-node scale), Spark ETL for ML | Streams batches into GPU training while CPU nodes decode/transform the next batch in parallel (pipelining) |
| **Ray Train** | Multi-node distributed model training (PyTorch DDP/FSDP, DeepSpeed, XGBoost, LightGBM) | Manual `torchrun` + SSH scripts | Handles worker rendezvous, rank env vars, checkpointing, and automatic restart on node failure |
| **Ray Tune** | Distributed hyperparameter optimization (grid, random, Optuna, ASHA early stopping) | Sequential loops, ad-hoc Slurm sweeps | Runs dozens of trials in parallel across CPUs/GPUs and kills underperforming trials early |
| **Ray Serve** | Production model & LLM serving (including vLLM multi-GPU inference) | Custom FastAPI + Gunicorn + Kubernetes routing | Dynamic batching, fractional GPU sharing, multi-model composition, independent replica autoscaling |

### How they fit together in an end-to-end AI pipeline

1. **Ray Data** reads Parquet/images/text from S3 or `/scratch` and runs CPU preprocessing (tokenizing, resizing) in a streaming pipeline.
2. **Ray Train** feeds those preprocessed batches directly from Ray's object store into multi-node PyTorch (`DDP`/`FSDP`) GPU workers.
3. **Ray Tune** wraps training runs to search learning rates, batch sizes, and architectures in parallel with early stopping (ASHA).
4. **Ray Serve** deploys the winning checkpoint behind an HTTP endpoint with request batching and autoscaling.

### Ray Data vs. Spark / Dask DataFrame

Ray Data is **not** a general SQL analytics engine (don't use it for complex multi-way SQL joins—use DuckDB, Polars, or Spark for that). It is purpose-built for **ML datasets**: streaming unstructured data (images, audio, video, PDFs, embeddings) and feeding GPU batch inference or training without running out of RAM.

## Why it matters

- Keeps expensive GPUs saturated by decoupling CPU-heavy preprocessing onto CPU workers while GPU workers stay focused on matrix math.
- Replaces brittle custom `torchrun` + Slurm rank-coordination boilerplate with a consistent Python API (`TorchTrainer`).
- Powers major open-source LLM stacks (such as multi-node `vLLM` serving and RLHF frameworks like `OpenRLHF` / `verl`).

## Example or commands

### Level 2 lab project: multi-worker hyperparameter sweep with Ray Tune

Install in a local virtual environment:

```bash
python3 -m venv .venv-ray
source .venv-ray/bin/activate
pip install "ray[tune]"
```

Run a self-contained multi-worker hyperparameter sweep (`tune_lab.py`) using the **ASHA** scheduler (which stops poorly performing trials early so compute goes to promising ones):

```python
import time
import ray
from ray import tune
from ray.tune.schedulers import ASHAScheduler

def objective(config):
    lr = config["lr"]
    momentum = config["momentum"]
    # Simulate an iterative training loop reporting validation loss each epoch
    loss = 1.0
    for epoch in range(1, 21):
        time.sleep(0.05)
        # Synthetic convex bowl centered near lr=0.05, momentum=0.9
        target_err = abs(lr - 0.05) * 10 + abs(momentum - 0.9)
        loss = target_err + (1.0 / (epoch + 1))
        tune.report({"loss": loss, "epoch": epoch})

if __name__ == "__main__":
    ray.init()

    scheduler = ASHAScheduler(
        metric="loss",
        mode="min",
        max_t=20,
        grace_period=4,
        reduction_factor=2,
    )

    tuner = tune.Tuner(
        objective,
        tune_config=tune.TuneConfig(
            scheduler=scheduler,
            num_samples=24,  # Run 24 parallel/queued trials across available cores
        ),
        param_space={
            "lr": tune.loguniform(1e-3, 0.5),
            "momentum": tune.uniform(0.5, 0.99),
        },
    )

    results = tuner.fit()
    best = results.get_best_result(metric="loss", mode="min")
    print("Best config:", best.config)
    print("Best loss:  ", round(best.metrics["loss"], 4))
    ray.shutdown()
```

### Ray Data batch inference sketch (GPU actors)

```python
import ray

ds = ray.data.read_parquet("s3://my-bucket/documents/")

class Embedder:
    def __init__(self):
        # Loaded ONCE per GPU actor, not per batch
        self.model = load_embedding_model().to("cuda")

    def __call__(self, batch):
        batch["embedding"] = self.model.encode(batch["text"])
        return batch

# Spin up 4 GPU actors and stream batches through them
embeddings = ds.map_batches(Embedder, compute=ray.data.ActorPoolStrategy(size=4), num_gpus=1, batch_size=64)
embeddings.write_parquet("s3://my-bucket/embeddings/")
```

## Verification

Not yet run on this host (`ray[tune]` is not installed globally). The `tune.Tuner` + `ASHAScheduler` script and `ray.data.ActorPoolStrategy` batch-inference pattern follow Ray 2.x APIs. Run `tune_lab.py` in a local `.venv-ray` environment to verify parallel trials and early stopping.

## Gotchas and follow-up

- **Use `ActorPoolStrategy` (callable class) for GPU `map_batches`, not a plain function:** A plain function reloads the neural network from disk on *every single batch*, destroying throughput. A class loads the model once in `__init__`.
- **Ray Data is not a replacement for DuckDB/Spark SQL:** For complex relational joins and BI queries, stick to DuckDB, Polars, or Spark; use Ray Data for streaming ML preprocessing and GPU batch inference.
- **Checkpointing with shared storage:** In multi-node `Ray Train` / `Ray Tune` jobs, always point `RunConfig(storage_path=...)` to a shared filesystem (`/scratch/$USER/ray_results` or S3), never node-local `/tmp`, or workers won't see each other's checkpoints.
- [ ] Run `tune_lab.py` in a local `.venv-ray` environment and compare total runtime with `num_samples=24` vs. a sequential loop.
- [ ] Next: [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](ray-on-slurm-and-kubernetes.md).

## Sources and related notes

- Ray AI Libraries overview: <https://docs.ray.io/en/latest/ray-overview/index.html>
- Ray Tune documentation: <https://docs.ray.io/en/latest/tune/index.html>
- Related: [Ray Core: tasks, actors, and the object store](ray-core-tasks-actors-object-store.md), [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](ray-on-slurm-and-kubernetes.md)
