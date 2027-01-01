# Compilers and optimization flags for HPC

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When `-march=native` crashed a job on half the cluster

A researcher compiles a C++ fluid-dynamics solver on the cluster's login node using `g++ -O3 -march=native` and sees a 3× speedup in local tests. When they submit a 32-node Slurm job, half the nodes crash immediately with `Illegal instruction (core dumped)` (`SIGILL`).

The login node had a newer Intel Ice Lake CPU with AVX-512 instructions, while the older compute partition still ran Broadwell CPUs that only supported AVX2. Compiling with `-march=native` emitted AVX-512 instructions that the older compute nodes could not execute.

## What I learned

In HPC, the compiler is often the biggest single performance multiplier before you even touch parallelization. Choosing the right compiler suite, optimization level, architecture target, and floating-point flags can change runtime by 2×–10×—or silently break numerical accuracy and portability.

### Common HPC compiler suites

| Suite | C / C++ / Fortran commands | Typical strengths |
| --- | --- | --- |
| **GNU (GCC)** | `gcc`, `g++`, `gfortran` | Ubiquitous, open source, strong baseline, default on almost every Linux cluster |
| **LLVM / Clang** | `clang`, `clang++`, `flang` | Fast compile times, clear diagnostics, strong GPU/OpenMP offload ecosystem |
| **Intel oneAPI** | `icx`, `icpx`, `ifx` (replaced legacy `icc`/`ifort`) | Tightly tuned vectorization and math libraries (oneMKL) for Intel x86_64 CPUs |
| **AMD AOCC** | `clang`, `clang++`, `flang` (AMD-tuned LLVM) | Tuned code generation and AOCL math libraries for AMD EPYC processors |
| **NVIDIA HPC SDK** | `nvc`, `nvc++`, `nvfortran` | OpenACC, OpenMP GPU offload, and CUDA Fortran support |

### Optimization levels and key flags

| Flag | What it does | When to use it |
| --- | --- | --- |
| `-O0` | No optimization (default) | Debugging with `gdb`; never use for production runs (often 5×–20× slower) |
| `-O2` | Safe, balanced optimizations (inlining, loop opts, scheduling) | Good conservative default when strict IEEE floating-point reproducibility matters |
| `-O3` | Aggressive optimizations including auto-vectorization and loop unrolling | Standard starting point for HPC compute kernels |
| `-march=<arch>` | Target a specific CPU microarchitecture (e.g., `znver4`, `sapphirerapids`, `x86-64-v3`) | Match the **compute partition** CPU, not necessarily the login node |
| `-mtune=<arch>` | Schedule instructions for `<arch>` while keeping backward compatibility | Heterogeneous clusters where one binary must run across multiple CPU generations |
| `-ffast-math` | Relaxes IEEE-754 rules (allows reassociation, assumes no `NaN`/`Inf`, enables FMA/reciprocal approximations) | Only after verifying numerical accuracy; can change results or break checks like `isnan()` |
| `-g` | Include debug symbols (can be combined with `-O3 -g`) | Essential for profiling (`perf`, Nsight) and readable stack traces with negligible runtime cost |
| `-fopt-info-vec` (GCC) | Prints which loops were vectorized and why others were skipped | Diagnosing why SIMD units are underutilized |

### Auto-vectorization and why loops fail to vectorize

Modern CPUs execute 4 (`AVX2`) or 8 (`AVX-512`) double-precision operations per cycle per FMA unit. The compiler can only auto-vectorize a loop if it can prove:
1. **No loop-carried dependencies:** Iteration `i` does not depend on the result of iteration `i-1`.
2. **No pointer aliasing:** Input and output arrays do not overlap in memory (use `restrict` in C, or compile-time guarantees in Fortran).
3. **Predictable control flow and stride-1 access:** Contiguous array access (`a[i]`) vectorizes cleanly; branches and indirect indexing (`a[idx[i]]`) hinder vectorization.

## Why it matters

- Compiling at `-O0` or without matching `-march` leaves most of a modern compute node's floating-point throughput unused.
- On heterogeneous clusters, building on a newer login node with `-march=native` causes `SIGILL` crashes on older compute nodes.
- Combining `-O3 -g` gives you full speed while keeping function and line-number information for profilers in Level 4.

## Example or commands

### Checking what architecture flags GCC detects on a node

```bash
# See what -march=native expands to on this specific CPU
gcc -march=native -Q --help=target | grep -E 'march|mtune|mavx|mfma'
```

### Comparing optimization levels and inspecting vectorization reports

Save a simple SAXPY kernel as `saxpy.c`:

```c
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

void saxpy(int n, double a, const double *restrict x, double *restrict y) {
    for (int i = 0; i < n; i++) {
        y[i] = a * x[i] + y[i];
    }
}

int main(void) {
    const int n = 50000000;
    double *x = malloc((size_t)n * sizeof(double));
    double *y = malloc((size_t)n * sizeof(double));
    for (int i = 0; i < n; i++) { x[i] = 1.0; y[i] = 2.0; }

    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    for (int r = 0; r < 10; r++) saxpy(n, 2.5, x, y);
    clock_gettime(CLOCK_MONOTONIC, &t1);

    double elapsed = (t1.tv_sec - t0.tv_sec) + (t1.tv_nsec - t0.tv_nsec) * 1e-9;
    printf("y[0]=%.2f elapsed=%.3fs\n", y[0], elapsed);
    free(x);
    free(y);
    return 0;
}
```

Compile at `-O0` vs. `-O3` with vectorization diagnostics:

```bash
gcc -O0 saxpy.c -o saxpy_O0 && ./saxpy_O0
gcc -O3 -march=x86-64-v3 -g -fopt-info-vec-optimized saxpy.c -o saxpy_O3 && ./saxpy_O3
```

Using `x86-64-v3` (AVX2 + FMA, supported by virtually all modern x86_64 cluster CPUs from Intel Haswell / AMD Zen onward) avoids `SIGILL` across mixed partitions while still enabling 256-bit SIMD.

## Verification

Not yet benchmarked on a live cluster; `gcc -O3 -march=x86-64-v3 -fopt-info-vec-optimized` and `gcc -march=native -Q --help=target` are standard GCC 11+ options on Linux.

## Gotchas and follow-up

- **Build on a compute node (or target the lowest common microarchitecture):** If you want `-march=native`, run your build inside an interactive `srun` session on the target partition.
- **Beware `-ffast-math` in shared libraries:** In GCC, linking even one object file compiled with `-ffast-math` can link `crtfastmath.o`, which sets CPU flush-to-zero (FTZ) flags process-wide and alters floating-point behavior in unrelated libraries.
- **Link optimized math libraries instead of hand-rolling linear algebra:** Always prefer vendor BLAS/LAPACK/FFTW (OpenBLAS, Intel oneMKL, AMD AOCL) over naive triple-nested loops.
- [ ] Compile the `saxpy.c` example at `-O0`, `-O2`, and `-O3 -march=x86-64-v3` and compare runtime and `-fopt-info-vec` output.
- [ ] Next note: [OpenMP basics](openmp-basics.md).

## Sources and related notes

- GCC Optimization Options: <https://gcc.gnu.org/onlinedocs/gcc/Optimize-Options.html>
- Related: [CPU architecture for HPC](../01-foundations/cpu-architecture-for-hpc.md), [Environment modules and Lmod](../02-using-a-cluster/environment-modules-and-lmod.md), [Build and compilation](../../build/)
