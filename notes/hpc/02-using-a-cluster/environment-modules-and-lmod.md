# Environment modules and Lmod

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## Why `gcc` was five years old and `mpicc` wasn't found

A user logs in to a cluster to compile a C++ MPI program. Running `gcc --version` prints GCC 8.5 (the OS default from years ago), and `mpicc` returns `command not found`. They assume MPI isn't installed and try to run `sudo apt install openmpi-bin`, which fails immediately because normal users never have `sudo` on a shared cluster.

The cluster actually has four versions of GCC, two versions of Intel oneAPI, and three MPI stacks installed—they are just hidden until you load them with **environment modules**.

## What I learned

On a multi-user HPC cluster, different groups need conflicting versions of compilers, MPI libraries, Python, and CUDA. Installing everything into `/usr/bin` would break dependencies. Instead, administrators install each package into its own isolated directory (such as `/opt/software/gcc/13.2.0/`) and use **Lmod** (or Tcl Environment Modules) to dynamically rewrite your shell's environment variables (`PATH`, `LD_LIBRARY_PATH`, `CPATH`, `MANPATH`).

### How Lmod works

Loading a module does not install or copy software. It simply runs a small Lua (or Tcl) modulefile that prepends directories to your shell's environment variables—and cleanly reverses those edits when you unload it.

### Essential `module` commands

| Command | What it does |
| --- | --- |
| `module avail` (or `ml av`) | Lists modules currently visible and loadable in your current compiler/MPI hierarchy |
| `module spider <name>` | Searches **all** installed modules on the cluster, including ones hidden behind a compiler or MPI prerequisite |
| `module spider <name>/<ver>` | Shows the exact prerequisite modules you must load first to unlock that version |
| `module load <name>/<ver>` | Loads a specific version of a module (e.g., `module load gcc/13.2.0 openmpi/4.1.6`) |
| `module list` (or `ml`) | Shows currently loaded modules |
| `module show <name>` | Displays the exact `PATH` and environment changes the modulefile makes |
| `module swap <a> <b>` | Replaces one module with another (e.g., swapping GCC for Intel) |
| `module purge` | Unloads all non-sticky modules to return to a clean baseline |
| `module save <set>` / `module restore <set>` | Saves or restores a named collection of loaded modules |

### Module hierarchy (why `module avail` hides software)

Lmod organizes HPC software in a hierarchy so you cannot accidentally mix incompatible ABIs (for example, loading an Open MPI built with Intel compilers alongside GCC):

1. **Core modules** (compilers, editors, standalone tools): visible immediately in `module avail`.
2. **Compiler-dependent modules** (MPI libraries, FFTW, OpenBLAS): appear in `module avail` only **after** you load a compiler (e.g., `module load gcc/13.2.0`).
3. **MPI-dependent modules** (HDF5-parallel, PETSc, LAMMPS): appear only **after** you load both a compiler and an MPI module.

If `module avail` doesn't show a package you expect, run `module spider <package>`—it searches the entire tree and tells you which compiler and MPI to load first.

## Why it matters

- **Reproducibility:** Pinning exact versions (`module load gcc/13.2.0 openmpi/4.1.6`) in every job script guarantees your job still works six months later when the site changes the default version.
- **Clean job scripts:** Starting job scripts with `module purge` prevents accidental environment leaks from whatever happened to be loaded in your login shell when you ran `sbatch`.
- **Avoiding ABI mismatches:** Lmod's hierarchy prevents subtle crashes caused by linking libraries built with different compilers or MPI implementations.

## Example or commands

### Discovering and loading a hidden MPI package

```bash
# 1. Search the whole cluster tree for HDF5
module spider hdf5

# 2. Check exact prerequisites for a specific version
module spider hdf5/1.14.3

# 3. Start clean and load the required chain
module purge
module load gcc/13.2.0 openmpi/4.1.6 hdf5/1.14.3

# 4. Verify what is active and where binaries come from
module list
which mpicc
```

### Illustrative `module spider hdf5/1.14.3` output

```text
----------------------------------------------------------------------------
  hdf5: hdf5/1.14.3
----------------------------------------------------------------------------
    You will need to load all module(s) on any one of the lines below
    before the "hdf5/1.14.3" module is available to load.

      gcc/13.2.0  openmpi/4.1.6
      intel/2024.1  impi/2021.12
```

### Standard block at the top of a Slurm job script

```bash
module purge
module load gcc/13.2.0
module load openmpi/4.1.6
module load python/3.11.6
```

## Verification

Not yet tested on a live Lmod installation. Commands and hierarchy behavior follow the official Lmod user documentation. Verify `module --version` and `module spider` on a cluster or in a container with Lmod installed.

## Gotchas and follow-up

- **Don't put heavy `module load` commands in `~/.bashrc`:** Loading compilers, Python, or MPI unconditionally in `~/.bashrc` can break non-interactive SSH sessions, `scp`/`rsync`, Open OnDemand apps, and future job scripts. Put `module load` inside each job script (or use `module save` / `module restore` for interactive work).
- **Sticky modules:** Some clusters mark a site-default module (like `StdEnv`) as *sticky* so `module purge` keeps it loaded. Use `module --force purge` only if you know why you need to remove it.
- **Unpinned versions:** `module load python` loads the site's current default, which may jump from 3.10 to 3.12 during a maintenance window and break your virtual environment. Always include the version number.
- [ ] On a cluster (or Lmod container), inspect a modulefile with `module show` to see how it modifies `PATH` and `LD_LIBRARY_PATH`.
- [ ] Next: [Introduction to Slurm: partitions, jobs, and states](introduction-to-slurm.md).

## Sources and related notes

- Lmod user guide: <https://lmod.readthedocs.io/en/latest/010_user.html>
- Related: [Shell and scripting](../../shell/README.md), [Connecting to a login node and transferring data](connecting-and-transferring-data.md)
