# Building scientific software with Spack and EasyBuild

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When compiling one chemistry package turned into a three-day dependency hunt

A group needs LAMMPS built with MPI, FFTW3, OpenBLAS, and CUDA on a cluster where users have no `sudo` access. Building from raw tarballs fails repeatedly: CMake is too old, the system GCC lacks C++17 support, HDF5 was compiled against a different MPI, and every manual `./configure` needs a dozen `--with-*` paths.

Using **Spack**, the user ran a single spec (`spack install lammps +mpi +cuda ^openmpi`) in their `/project` directory. Spack resolved the full dependency DAG, compiled every package with matching compiler and MPI ABIs, and generated Lmod modulefiles automatically.

## What I learned

Linux distro package managers (`apt`, `dnf`) install one global version of a library into `/usr`, built for generic x86_64 CPUs, and require root. HPC clusters need **multiple versions** of the same software built with **different compilers, MPIs, and CPU microarchitectures** side by side. **Spack** and **EasyBuild** solve this problem.

### Spack vs. EasyBuild

| Aspect | Spack | EasyBuild |
| --- | --- | --- |
| **Core model** | Flexible **spec syntax** (`pkg@ver %compiler +variant ^dep`) resolved by a concretizer | Explicit **EasyConfig** (`.eb`) recipes tied to fixed **toolchains** (`foss-2023b`, `intel-2023b`) |
| **Who typically uses it** | Both individual HPC users (no root needed) and cluster admins | Primarily HPC sysadmins building curated, reproducible site-wide module trees |
| **Module generation** | Generates Lmod / Tcl modulefiles (`spack module lmod refresh`) | Automatically creates Lmod / Tcl modulefiles during installation |
| **Environments & reproducibility** | `spack.yaml` + `spack.lock` (like `Cargo.lock` or `poetry.lock`) | Versioned `.eb` files tested across EuroHPC / academic sites |
| **Strength** | Effortlessly explore combinations (e.g., swap MPICH for Open MPI or enable `+cuda`) | Battle-tested, deterministic builds with curated patch sets for notoriously finicky scientific codes |

### Spack spec syntax cheat sheet

| Sigil | Meaning | Example |
| --- | --- | --- |
| `@` | Version (or range) | `hdf5@1.14.3` |
| `%` | Compiler | `%gcc@12.3.0` |
| `+` / `~` | Enable / disable variant | `+mpi ~fortran +cuda` |
| `^` | Dependency constraint | `^openmpi@4.1.6` |
| `target=` | CPU microarchitecture | `target=x86_64_v3` |

## Why it matters

- Never waste days manually compiling 20 nested scientific libraries with incompatible ABIs.
- Spack environments (`spack.yaml` + `spack.lock`) let you reproduce an exact software stack for a published paper or migrate it to another cluster.
- Knowing how EasyBuild toolchains (`foss`, `gompi`, `intel`) work makes reading cluster `module avail` trees immediately clear.

## Example or commands

### Installing a package in a Spack environment (no root required)

```bash
# Clone Spack into a shared project directory (not $HOME if inode-limited)
git clone --depth=2 https://github.com/spack/spack.git /project/$USER/spack
source /project/$USER/spack/share/spack/setup-env.sh

# Discover existing system compilers and external tools (e.g., Slurm, CUDA)
spack compiler find
spack external find slurm cmake

# Create an isolated project environment
spack env create cfd-env
spack env activate cfd-env

# Add specs, concretize (resolve DAG), and inspect before building
spack add openmpi@4.1.6 +pmi
spack add fftw +mpi
spack concretize -f
spack spec -I fftw

# Build in parallel
spack install -j 8
```

### Installing a package with EasyBuild

```bash
# Dry-run to inspect the dependency tree for an EasyConfig
eb --dry-run GROMACS-2023.3-foss-2023a.eb

# Build and install the package plus any missing dependencies (--robot)
eb GROMACS-2023.3-foss-2023a.eb --robot
```

### Level 3 project: run an MPI program across two or more VMs through Slurm

To complete Level 3 hands-on before moving to Performance:
1. Create two Ubuntu 24.04 VMs (`node1`, `node2`) on the same virtual network with matching `/etc/hosts` entries, passwordless SSH, and a shared `/shared` directory (NFS or Vagrant shared folder).
2. Install `slurm-wlm`, `munge`, `openmpi-bin`, and `libopenmpi-dev` on both VMs, copy the same `/etc/munge/munge.key` and `/etc/slurm/slurm.conf` (listing both `node1` and `node2`), and verify `sinfo` shows both nodes `idle`.
3. Compile `mpi_hello_reduce.c` from [MPI basics](mpi-basics-open-mpi-mpich.md) into `/shared/mpi_hello_reduce`.
4. Submit a 2-node Slurm script (`#SBATCH --nodes=2 --ntasks-per-node=2`) running `srun /shared/mpi_hello_reduce` and confirm the output prints ranks from **both** `node1` and `node2` and computes the correct `MPI_Reduce` sum.

## Verification

Not yet tested in a live Spack/EasyBuild installation; Spack CLI commands (`spack env create`, `spack concretize`, `spack install`) and EasyBuild (`eb --robot`) follow current upstream documentation.

## Gotchas and follow-up

- **Watch your `/home` inode quota:** Spack creates tens of thousands of files when building packages. Always put Spack's `install_tree` and build stage on `/project` or `/scratch` (or `$TMPDIR` for `build_stage`), never in `/home`.
- **Use binary buildcaches when available:** Compiling LLVM or GCC from scratch can take hours; configure a Spack buildcache or reuse the cluster's existing compiler via `spack compiler find`.
- **Reuse system Slurm/MPI/RDMA:** Declare the cluster's Slurm and InfiniBand/UCX libraries as `externals` in `packages.yaml` so Spack builds against the fabric drivers rather than generic TCP.
- [ ] Complete the Level 3 multi-VM MPI + Slurm project.
- [ ] Level 3 complete! Next: [Level 4: Performance](../README.md#level-4-performance).

## Sources and related notes

- Spack documentation: <https://spack.readthedocs.io/>
- EasyBuild documentation: <https://docs.easybuild.io/>
- Related: [Environment modules and Lmod](../02-using-a-cluster/environment-modules-and-lmod.md), [Storage tiers: home, project, and scratch](../02-using-a-cluster/storage-tiers-home-project-scratch.md)
