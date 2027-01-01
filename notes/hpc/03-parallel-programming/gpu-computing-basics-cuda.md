# GPU computing basics with CUDA

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When moving a loop to an A100 GPU made it 4× slower

A researcher ports a 1-million-element vector addition to CUDA on an NVIDIA A100 and measures total wall time from Python/C. The GPU version takes 1.8 ms, while the CPU version took 0.4 ms.

The actual GPU kernel took only 0.02 ms. The other 1.78 ms was spent copying the input arrays from host RAM to GPU HBM over PCIe (`cudaMemcpyHostToDevice`) and copying the result back (`cudaMemcpyDeviceToHost`) for a single trivial operation. GPUs only pay off when you keep data resident in GPU memory across many operations (high **arithmetic intensity**).

## What I learned

CPUs optimize for **low latency** on a few complex threads (huge caches, branch predictors, out-of-order execution). GPUs optimize for **massive throughput** across tens of thousands of lightweight threads executing the same instructions on different data (**SIMT** — Single Instruction, Multiple Threads).

### CPU vs. GPU execution model

| Aspect | CPU (e.g., AMD EPYC / Intel Xeon) | GPU (e.g., NVIDIA A100 / H100) |
| --- | --- | --- |
| **Parallelism scale** | Tens to low hundreds of threads | Tens of thousands to millions of threads |
| **Memory bandwidth** | ~200–500 GB/s (DDR5) | ~1,500–3,350 GB/s (HBM2e / HBM3) |
| **Memory size** | 256 GB – 2 TB per node | 40–80+ GB per GPU (separate from host RAM) |
| **Best suited for** | Branch-heavy logic, serial control, irregular graphs | Dense linear algebra, stencils, FFTs, ML training/inference |

### CUDA hierarchy: Grid, Block, Warp, Thread

| Level | Description | Hardware mapping |
| --- | --- | --- |
| **Thread** | Single execution lane with its own registers | Runs on a CUDA core |
| **Warp** | Group of **32 threads** executed in lockstep | Scheduled together on a Streaming Multiprocessor (SM); branching inside a warp causes **warp divergence** |
| **Block** | Group of threads (typically 128–1024, a multiple of 32) | Runs on a single SM; threads in a block can share fast **shared memory** and call `__syncthreads()` |
| **Grid** | All blocks launched by a single kernel call (`<<<gridDim, blockDim>>>`) | Distributed across all SMs on the GPU |

### GPU memory hierarchy (fastest to slowest)

1. **Registers** (private to each thread, ~1 cycle)
2. **Shared memory / L1 cache** (shared within a block, on-chip SRAM, ~10–30 cycles)
3. **L2 cache** (shared across all SMs)
4. **Global memory (HBM/GDDR)** (large, high bandwidth, ~200–400 cycles latency; access must be **coalesced** so adjacent threads read adjacent addresses)
5. **Host RAM over PCIe / NVLink** (much slower than HBM; minimize host-device transfers)

### Beyond raw CUDA

You rarely need to write every kernel in raw CUDA C++. In HPC and AI, teams choose the highest-level layer that meets performance goals:
- **Drop-in libraries:** cuBLAS, cuFFT, cuSPARSE, Thrust, PyTorch, CuPy, JAX
- **Directives / portable C++:** OpenACC, OpenMP GPU offload, Kokkos, SYCL, HIP (AMD ROCm)
- **Custom CUDA C++ / Triton kernels:** When no library covers your fused operation

## Why it matters

- Most modern Top500 supercomputers and AI clusters derive 80%+ of their FLOPS from GPUs.
- Understanding memory transfers, coalesced access, and warp execution helps you diagnose why a GPU job is sitting at 10% utilization in `nvidia-smi`.

## Example or commands

### Minimal CUDA vector addition (`vec_add.cu`)

```cuda
#include <cuda_runtime.h>
#include <stdio.h>

__global__ void vec_add(const float *a, const float *b, float *c, int n) {
    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    if (idx < n) {
        c[idx] = a[idx] + b[idx];
    }
}

int main(void) {
    const int n = 1 << 20; // 1M elements
    const size_t bytes = (size_t)n * sizeof(float);

    float *a, *b, *c;
    // Unified Memory simplifies examples; use explicit cudaMalloc + cudaMemcpy in production
    cudaMallocManaged(&a, bytes);
    cudaMallocManaged(&b, bytes);
    cudaMallocManaged(&c, bytes);

    for (int i = 0; i < n; i++) { a[i] = 1.0f; b[i] = 2.0f; }

    int threads = 256;
    int blocks = (n + threads - 1) / threads;
    vec_add<<<blocks, threads>>>(a, b, c, n);
    cudaDeviceSynchronize();

    printf("c[0]=%.1f c[n-1]=%.1f\n", c[0], c[n - 1]);
    cudaFree(a); cudaFree(b); cudaFree(c);
    return 0;
}
```

### Compiling and running on a Slurm GPU node

```bash
# Check GPU compute capability (e.g., 8.0 for A100, 9.0 for H100)
nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv

# Compile targeting A100 (sm_80)
nvcc -O3 -arch=sm_80 vec_add.cu -o vec_add
./vec_add
```

Slurm GPU job snippet:

```bash
#!/bin/bash
#SBATCH --job-name=cuda_test
#SBATCH --partition=gpu
#SBATCH --gres=gpu:1
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=00:10:00

module load cuda
./vec_add
```

### Measured results on an NVIDIA GeForce RTX 2080 SUPER (`sm_75`)

Tested locally with **CUDA 12.0** (`nvcc -O3 -arch=sm_75`) on an **NVIDIA GeForce RTX 2080 SUPER** (Compute Capability `7.5`, 48 SMs, 8 GiB GDDR6, 256-bit bus) paired with an Intel Core i9-10980XE host.

#### 1. PCIe transfer overhead vs. kernel time (`vec_add`)

Using explicit `cudaMalloc`/`cudaMemcpy` and `cudaEventRecord` timers (plus a `CUDA_CHECK` error-handling macro), we compared single-core CPU `vec_add` against GPU runs with **pageable** (`malloc`) and **pinned** (`cudaMallocHost`) host memory:

| Problem size | Mode | H2D transfer | Kernel time | D2H transfer | Total wall time | Kernel bandwidth |
| --- | --- | --- | --- | --- | --- | --- |
| **1M floats** (4 MB/array) | CPU (1 core) | — | — | — | `1.790 ms` | — |
| **1M floats** (4 MB/array) | GPU (pageable) | `1.388 ms` (`6.0 GB/s`) | **`0.027 ms`** | `0.611 ms` | `2.027 ms` | **`464.2 GB/s`** |
| **1M floats** (4 MB/array) | GPU (pinned) | `1.039 ms` (`8.1 GB/s`) | `0.136 ms` | `0.447 ms` | `1.623 ms` | — |
| **16M floats** (64 MB/array) | CPU (1 core) | — | — | — | `28.291 ms` | — |
| **16M floats** (64 MB/array) | GPU (pageable) | `17.834 ms` (`7.5 GB/s`) | **`0.461 ms`** | `8.210 ms` | `26.505 ms` | **`436.4 GB/s`** |
| **16M floats** (64 MB/array) | GPU (pinned) | `17.221 ms` (`7.8 GB/s`) | `0.582 ms` | `7.531 ms` | `25.334 ms` | — |

The numbers reproduce the opening incident directly: for 1M floats, the GPU kernel itself runs **66× faster** than the CPU (`0.027 ms` vs. `1.790 ms`), yet **98.6% of total time** is spent moving arrays over PCIe, making the pageable GPU run slower end-to-end than the CPU. Switching to pinned host memory (`cudaMallocHost`) avoids the driver's extra staging copy and trims transfer time, while real speedups come from keeping arrays resident in GPU memory across many iterations.

#### 2. Coalesced vs. strided global memory access (16M floats, 64 MB copy)

To measure the penalty of uncoalesced warp accesses, a copy kernel reads and writes `idx = (tid * stride) % n` across 16M floats (averaged over 10 runs):

| Stride | Kernel time | Effective GDDR6 bandwidth | Slowdown vs. coalesced |
| --- | --- | --- | --- |
| `1` (coalesced) | `0.319 ms` | **`421.0 GB/s`** | `1.0×` |
| `2` | `1.073 ms` | `125.1 GB/s` | `3.4×` |
| `4` | `2.319 ms` | `57.9 GB/s` | `7.3×` |
| `8` | `4.120 ms` | `32.6 GB/s` | `12.9×` |
| `16` | `6.347 ms` | `21.1 GB/s` | `20.0×` |
| `32` (worst-case warp stride) | `8.926 ms` | **`15.0 GB/s`** | **`28.0×`** |

At `stride = 1`, each 32-thread warp merges into contiguous 128-byte cache-line transactions, reaching `421 GB/s` (85% of the RTX 2080 SUPER's 496 GB/s peak). At `stride = 32`, every thread in a warp hits a different cache line, wasting 96% of fetched bytes and collapsing bandwidth to `15 GB/s`.

## Verification

Compiled and tested locally with `nvcc 12.0` (`-O3 -arch=sm_75`) on an NVIDIA GeForce RTX 2080 SUPER (`sm_75`, 8 GiB, driver `595.99.02`): verified `nvidia-smi --query-gpu`, `vec_add.cu` (`c[0]=3.0 c[n-1]=3.0`), pageable vs. pinned PCIe transfer timing, and coalesced vs. strided memory-bandwidth sweeps.

## Gotchas and follow-up

- **Always check CUDA error codes:** Kernel launches are asynchronous; wrap API calls in an error-checking macro and call `cudaGetLastError()` after launches so silent out-of-bounds or invalid-architecture failures don't print zeros.
- **Match `-arch=sm_XX` to the target GPU:** Compiling for `sm_90` (H100) and running on `sm_80` (A100) fails with `no kernel image is available for execution on the device`.
- **Keep `CUDA_VISIBLE_DEVICES` untouched under Slurm:** Slurm sets `CUDA_VISIBLE_DEVICES` automatically for `--gres=gpu:N`; overriding it in your script can cause jobs to collide on GPU 0.
- [x] On a GPU machine, inspect `nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv` and compile `vec_add.cu`.
- [ ] Next note: [Building scientific software with Spack and EasyBuild](building-scientific-software-spack-easybuild.md).

## Sources and related notes

- NVIDIA CUDA C++ Programming Guide: <https://docs.nvidia.com/cuda/cuda-c-programming-guide/>
- Related: [NVIDIA A100](../../kernel/gpu/Nvidia-A100.md), [NVIDIA GPU brands](../../kernel/gpu/NVIDIA_GPU_brands.md), [Profiling with `perf` and NVIDIA Nsight](../04-performance/profiling-perf-and-nvidia-nsight.md)
