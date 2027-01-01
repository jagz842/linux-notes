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

## Verification

Not yet tested on a live CUDA GPU node; `vec_add.cu`, `nvcc -arch=sm_80`, and `nvidia-smi --query-gpu` are standard CUDA Toolkit commands.

## Gotchas and follow-up

- **Always check CUDA error codes:** Kernel launches are asynchronous; wrap API calls in an error-checking macro and call `cudaGetLastError()` after launches so silent out-of-bounds or invalid-architecture failures don't print zeros.
- **Match `-arch=sm_XX` to the target GPU:** Compiling for `sm_90` (H100) and running on `sm_80` (A100) fails with `no kernel image is available for execution on the device`.
- **Keep `CUDA_VISIBLE_DEVICES` untouched under Slurm:** Slurm sets `CUDA_VISIBLE_DEVICES` automatically for `--gres=gpu:N`; overriding it in your script can cause jobs to collide on GPU 0.
- [ ] On a GPU machine, inspect `nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv` and compile `vec_add.cu`.
- [ ] Next note: [Building scientific software with Spack and EasyBuild](building-scientific-software-spack-easybuild.md).

## Sources and related notes

- NVIDIA CUDA C++ Programming Guide: <https://docs.nvidia.com/cuda/cuda-c-programming-guide/>
- Related: [NVIDIA A100](../../kernel/gpu/Nvidia-A100.md), [NVIDIA GPU brands](../../kernel/gpu/NVIDIA_GPU_brands.md), [Profiling with `perf` and NVIDIA Nsight](../04-performance/profiling-perf-and-nvidia-nsight.md)
