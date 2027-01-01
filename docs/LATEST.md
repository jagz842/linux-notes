# Latest learning and read later

[Home](../README.md) · [Topics](topics.md) · [Inbox](../notes/inbox/README.md) · [Adding notes](CONTRIBUTING.md)

Read an unchecked entry when you have time, then tick it off. Keep checked entries here as a learning history.

The note helper adds a dated entry at the top of the queue. For notes added manually or substantially revised, [log the change yourself](CONTRIBUTING.md#add-or-update-a-note-manually).

## Reading queue

<!-- entries -->
- [ ] 2027-01-01 — [Securing a multi-user cluster](../notes/hpc/06-advanced/securing-a-multi-user-cluster.md) — SSH/MFA, compute egress isolation, `pam_slurm_adopt`, Apptainer vs. rootful Docker, and the Level 6 containerized Slurm lab.
- [ ] 2027-01-01 — [Slurm compared with Kubernetes for batch workloads](../notes/hpc/06-advanced/slurm-vs-kubernetes-batch-workloads.md) — Gang scheduling, fair-share, bare-metal RDMA vs. Kueue/Volcano, and side-by-side batch job examples.
- [ ] 2027-01-01 — [HPC in the cloud](../notes/hpc/06-advanced/hpc-in-the-cloud.md) — Elastic scale-to-zero Slurm (AWS ParallelCluster, CycleCloud, GCP), EFA/InfiniBand, FSx for Lustre, and egress cost traps.
- [ ] 2027-01-01 — [Workflow managers: Snakemake and Nextflow](../notes/hpc/06-advanced/workflow-managers-snakemake-nextflow.md) — Pull-based vs. dataflow DAG execution, Slurm + Apptainer integration, and `-resume` recovery.
- [ ] 2027-01-01 — [Cluster monitoring with Prometheus and Grafana](../notes/hpc/05-cluster-administration/cluster-monitoring-prometheus-grafana.md) — `node_exporter`, `dcgm-exporter`, Slurm exporter, key HPC alerts, and the Level 5 3-VM mini-cluster project.
- [ ] 2027-01-01 — [Web access to the cluster with Open OnDemand](../notes/hpc/05-cluster-administration/web-access-open-ondemand.md) — Per-user NGINX (PUN), `clusters.d` and `ood_portal.yml` config, and Slurm-backed Interactive Apps.
- [ ] 2027-01-01 — [Time synchronization with chrony, and why Slurm depends on it](../notes/hpc/05-cluster-administration/time-synchronization-chrony-slurm.md) — MUNGE 300s TTL, two-tier head-node NTP hierarchy, and `chronyc tracking`/`sources` verification.
- [ ] 2027-01-01 — [Central identity with LDAP](../notes/hpc/05-cluster-administration/central-identity-with-ldap.md) — Cluster-wide UID/GID consistency, FreeIPA vs. OpenLDAP, SSSD caching, and `/etc/nsswitch.conf`.
- [ ] 2027-01-01 — [High-speed networking: InfiniBand and RDMA](../notes/hpc/05-cluster-administration/high-speed-networking-infiniband-rdma.md) — Kernel-bypass RDMA, Subnet Manager (`opensm`), RoCE v2 vs. InfiniBand, and `ibstat`/`ib_write_bw` checks.
- [ ] 2027-01-01 — [Parallel filesystems: Lustre, BeeGFS, and IBM Storage Scale (GPFS)](../notes/hpc/05-cluster-administration/parallel-filesystems-lustre-beegfs-gpfs.md) — MDS/OST architecture, comparing Lustre/BeeGFS/GPFS, and tuning file striping with `lfs setstripe`.
- [ ] 2027-01-01 — [Shared storage with NFS](../notes/hpc/05-cluster-administration/shared-storage-with-nfs.md) — NFSv4.2 `hard` mounts, `nconnect`, `root_squash`, `/etc/exports`, and tuning `nfsd` threads.
- [ ] 2027-01-01 — [Slurm partitions, QOS, and fair-share scheduling](../notes/hpc/05-cluster-administration/slurm-partitions-qos-fair-share.md) — Multifactor priority, FairTree, backfill, `sacctmgr` accounts/QOS, and inspecting `sshare`/`sprio`.
- [ ] 2027-01-01 — [Slurm administration: munge, slurmctld, slurmd, and slurmdbd](../notes/hpc/05-cluster-administration/slurm-administration-munge-daemons.md) — Core daemon ports, MUNGE verification, `slurm.conf` skeleton, `slurmd -C`, and `scontrol` operations.
- [ ] 2027-01-01 — [Cluster provisioning with Warewulf or xCAT](../notes/hpc/05-cluster-administration/cluster-provisioning-warewulf-xcat.md) — Stateless vs. stateful PXE boot, Warewulf 4 OCI node images and overlays, and IPMI control.
- [ ] 2027-01-01 — [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](../notes/hpc/04-performance/benchmarks-hpl-hpcg-stream-osu.md) — Compute, sparse, memory-bandwidth, and MPI fabric benchmarks, plus the Level 4 strong-scaling project.
- [ ] 2027-01-01 — [Strong and weak scaling studies](../notes/hpc/04-performance/strong-and-weak-scaling-studies.md) — Efficiency formulas, diagnosing scaling breakdown, and an automated strong-scaling sweep script.
- [ ] 2027-01-01 — [Profiling with `perf` and NVIDIA Nsight](../notes/hpc/04-performance/profiling-perf-and-nvidia-nsight.md) — Reading `perf stat` hardware counters, `perf record` call graphs, and the `nsys` → `ncu` GPU workflow.
- [ ] 2027-01-01 — [Process binding, CPU affinity, and NUMA](../notes/hpc/04-performance/process-binding-cpu-affinity-numa.md) — `OMP_PROC_BIND` (`close` vs. `spread`), `srun --cpu-bind`, `numactl` policies, and `lstopo`/`numastat`.
- [ ] 2027-01-01 — [Building scientific software with Spack and EasyBuild](../notes/hpc/03-parallel-programming/building-scientific-software-spack-easybuild.md) — Spack spec syntax and environments, EasyBuild toolchains, and the Level 3 multi-VM MPI + Slurm project.
- [ ] 2027-01-01 — [GPU computing basics with CUDA](../notes/hpc/03-parallel-programming/gpu-computing-basics-cuda.md) — Grid/block/warp/thread hierarchy, GPU memory tiers, `vec_add.cu` example, and Slurm `--gres=gpu` usage.
- [ ] 2027-01-01 — [Hybrid MPI and OpenMP jobs](../notes/hpc/03-parallel-programming/hybrid-mpi-and-openmp-jobs.md) — Balancing ranks per NUMA domain vs. threads per rank, `MPI_Init_thread`, and Slurm placement flags.
- [ ] 2027-01-01 — [MPI basics with Open MPI and MPICH](../notes/hpc/03-parallel-programming/mpi-basics-open-mpi-mpich.md) — Point-to-point vs. collectives, avoiding eager/rendezvous deadlocks, `srun` vs. `mpirun`, and a C reduce example.
- [ ] 2027-01-01 — [OpenMP basics](../notes/hpc/03-parallel-programming/openmp-basics.md) — Fork-join model, `reduction` vs. data races, loop schedules, and a parallel $\pi$ integration example.
- [ ] 2027-01-01 — [Compilers and optimization flags for HPC](../notes/hpc/03-parallel-programming/compilers-and-optimization-flags.md) — GCC/Clang/Intel/AMD/NVIDIA suites, `-O3`, `-march` portability, `-ffast-math` risks, and vectorization reports.
- [ ] 2027-01-01 — [Deploying Spark: standalone, YARN, and Kubernetes](../notes/data-engineering/03-apache-spark/deploying-spark-standalone-yarn-kubernetes.md) — Cluster managers, `client` vs. `cluster` deploy mode, `spark-submit`, Kubernetes Shuffle Tracking, and the Level 3 Docker PySpark log pipeline.
- [ ] 2027-01-01 — [PySpark performance: avoiding Python UDF bottlenecks with Arrow/Pandas UDFs](../notes/data-engineering/03-apache-spark/pyspark-performance-and-arrow-udfs.md) — JVM vs. Python worker boundary, built-in `F.*` vs. `@pandas_udf` vs. `@udf`, Iterator pattern for model loading, and a 3-way benchmark script.
- [ ] 2027-01-01 — [Joins, shuffles, broadcast variables, and memory tuning](../notes/data-engineering/03-apache-spark/spark-joins-shuffles-and-memory-tuning.md) — Broadcast vs. Sort-Merge joins, Adaptive Query Execution (AQE), Unified Memory layout, executor sizing, and `persist()` levels.
- [ ] 2027-01-01 — [Spark DataFrames, Spark SQL, and the Catalyst optimizer](../notes/data-engineering/03-apache-spark/spark-dataframes-sql-and-catalyst.md) — RDD vs. DataFrame vs. SQL, Catalyst's 4 phases, Tungsten whole-stage codegen, predicate pushdown, and reading `.explain("formatted")`.
- [ ] 2027-01-01 — [Spark architecture: driver, executors, DAGs, stages, and tasks](../notes/data-engineering/03-apache-spark/spark-architecture-driver-executors-dags.md) — Driver/executor roles, lazy evaluation, narrow vs. wide transformations, shuffle stage boundaries, lineage recovery, and reading the Spark UI.
- [ ] 2027-01-01 — [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](../notes/data-engineering/02-distributed-python/ray-on-slurm-and-kubernetes.md) — Slurm vs. KubeRay trade-offs, dynamic port/temp-dir isolation on Slurm, and a KubeRay `RayJob` manifest.
- [ ] 2027-01-01 — [Ray for AI/ML: Ray Data, Ray Train, Ray Tune, and Ray Serve](../notes/data-engineering/02-distributed-python/ray-for-ai-ml.md) — How Ray Data, Train, Tune, and Serve fit together, plus a runnable Ray Tune ASHA hyperparameter sweep lab.
- [ ] 2027-01-01 — [Ray Core: tasks, actors, and the object store](../notes/data-engineering/02-distributed-python/ray-core-tasks-actors-object-store.md) — Stateless tasks, stateful actors, Plasma shared memory (`ray.put`), and avoiding sequential `ray.get` loops.
- [ ] 2027-01-01 — [Running Dask on a Slurm cluster (`dask-jobqueue` and `dask-mpi`)](../notes/data-engineering/02-distributed-python/dask-on-slurm.md) — Elastic `SLURMCluster` vs. static `dask-mpi`, fabric interfaces, `$SLURM_TMPDIR` spill, and dashboard SSH tunneling.
- [ ] 2027-01-01 — [Dask fundamentals: Arrays, DataFrames, Delayed, and Futures](../notes/data-engineering/02-distributed-python/dask-fundamentals.md) — Dask APIs, schedulers, chunk sizing, lazy task graphs, and local distributed cluster examples.
- [ ] 2027-01-01 — [Single-node high-speed analytics: DuckDB and Polars (before going distributed)](../notes/data-engineering/01-foundations/single-node-analytics-duckdb-polars.md) — Compare Pandas, Polars, DuckDB, and Spark, plus a reproducible CSV-to-Parquet benchmark lab script.
- [ ] 2027-01-01 — [Partitioning, shuffling, and data skew](../notes/data-engineering/01-foundations/partitioning-shuffling-and-data-skew.md) — Storage vs. compute partitioning, narrow vs. wide shuffles, broadcast joins, and key salting for skew.
- [ ] 2027-01-01 — [Object storage (S3, MinIO) vs. HDFS vs. POSIX filesystems](../notes/data-engineering/01-foundations/object-storage-vs-hdfs-vs-posix.md) — Why S3 replaced HDFS, non-atomic renames, MinIO, and querying Parquet over HTTP with DuckDB.
- [ ] 2027-01-01 — [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](../notes/data-engineering/01-foundations/row-vs-columnar-storage-parquet-arrow.md) — Column pruning, row-group predicate pushdown, Parquet vs. Arrow, and Zstd vs. Snappy compression.
- [ ] 2027-01-01 — [Big Data and AI frameworks vs. HPC: Spark, Dask, and Ray](../notes/data-engineering/01-foundations/big-data-vs-hpc-spark-dask-ray.md) — Start the data engineering path: compare MPI/HPC against Dask, Ray, and Spark, and see how Dask/Ray run on Slurm.
- [ ] 2027-01-01 — [Storage tiers: home, project, and scratch](../notes/hpc/02-using-a-cluster/storage-tiers-home-project-scratch.md) — Home/project/scratch/`$TMPDIR` tiers, space vs. inode quotas, staging small files, and the Level 2 Slurm VM lab.
- [ ] 2027-01-01 — [Monitoring and accounting with `squeue`, `sacct`, and `seff`](../notes/hpc/02-using-a-cluster/monitoring-and-accounting-squeue-sacct-seff.md) — Live monitoring (`squeue`, `sstat`), historical accounting (`sacct`, `ExitCode`), and right-sizing jobs with `seff`.
- [ ] 2027-01-01 — [Job arrays](../notes/hpc/02-using-a-cluster/job-arrays.md) — `--array` syntax, concurrency throttling (`%N`), manifest-driven scripts, and managing array tasks.
- [ ] 2027-01-01 — [Interactive jobs with `srun` and `salloc`](../notes/hpc/02-using-a-cluster/interactive-jobs-srun-salloc.md) — Interactive CPU/GPU shells with `--pty`, attaching to live jobs (`--overlap`), and avoiding idle-allocation traps.
- [ ] 2027-01-01 — [Slurm job scripts with `sbatch`](../notes/hpc/02-using-a-cluster/slurm-job-scripts-sbatch.md) — `#SBATCH` directives, matching resource requests to workloads, `--test-only`, and `--dependency` chaining.
- [ ] 2027-01-01 — [Introduction to Slurm: partitions, jobs, and states](../notes/hpc/02-using-a-cluster/introduction-to-slurm.md) — Slurm concepts, job state/pending reason tables, fair-share scheduling, and backfilling.
- [ ] 2027-01-01 — [Environment modules and Lmod](../notes/hpc/02-using-a-cluster/environment-modules-and-lmod.md) — Module hierarchy, `module spider` vs. `module avail`, and pinning versions in job scripts.
- [ ] 2027-01-01 — [Connecting to a login node and transferring data](../notes/hpc/02-using-a-cluster/connecting-and-transferring-data.md) — SSH `ControlMaster` config, DTNs, `rsync -avhP` vs. `scp`/Globus, and packing small files.
- [ ] 2027-01-01 — [CPU architecture for HPC: cores, sockets, caches, SIMD, and NUMA](../notes/hpc/01-foundations/cpu-architecture-for-hpc.md) — Hardware hierarchy, cache locality, NUMA first-touch, and a tested `lscpu`/`numactl`/`free` lab walkthrough.
- [ ] 2027-01-01 — [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](../notes/hpc/01-foundations/measuring-performance-flops-bandwidth-latency.md) — Peak FLOPS math, the Roofline model, and comparing HPL (Top500), HPCG, Green500, and IO500.
- [ ] 2027-01-01 — [Amdahl's law and Gustafson's law](../notes/hpc/01-foundations/amdahls-law-and-gustafsons-law.md) — Strong versus weak scaling, parallel efficiency, and a Python script to compute speedup ceilings.
- [ ] 2027-01-01 — [Types of parallelism: task, data, shared memory, and distributed memory](../notes/hpc/01-foundations/types-of-parallelism.md) — Workload patterns, memory models, Flynn's taxonomy, and oversubscription/false-sharing pitfalls.
- [ ] 2026-12-30 — [Cryptographic Bill of Materials (CBOM) for compliance and operations](../notes/cryptography/06-post-quantum/cryptographic-bill-of-materials-cbom.md) — CycloneDX 1.6 CBOM structure, compliance crosswalk, five-layer audit checklist, and reusable Markdown templates.
- [ ] 2026-12-23 — [Codex CLI status line configuration](../notes/ai/statusline/codex-statusline-guide/codex-statusline-guide.md) — Configure `[tui]` in `config.toml` to show model with reasoning, project name, 5-hour/weekly limits, and used tokens.
- [ ] 2026-12-23 — [Antigravity CLI custom status line](../notes/ai/statusline/agy-statusline-guide/agy-statusline-guide.md) — Configure a status line script showing session context tokens used, 5-hour limit %, and weekly limit %.
- [ ] 2026-12-22 — [OverlayFS in Docker](../notes/virtualization/docker/overlayfs-in-docker.md) — Diagnose copy-up, writable-layer growth, and which data survives container replacement.
- [ ] 2026-12-18 — [CIS Benchmarks and OpenSCAP](../notes/cryptography/08-defending-linux/cis-benchmarks-and-openscap.md) — Baselines, SCAP terms, reading results, and scanning with oscap or usg.
- [ ] 2026-12-18 — [Incident response on Linux: triage, evidence, and recovery](../notes/cryptography/08-defending-linux/incident-response-on-linux.md) — Ebury, response phases, order of volatility, persistence locations, and a triage script.
- [ ] 2026-12-18 — [Intrusion detection with Suricata and Wazuh](../notes/cryptography/08-defending-linux/intrusion-detection-suricata-wazuh.md) — Target's ignored alerts, detection types, Suricata eve.json, and Wazuh components.
- [ ] 2026-12-18 — [Vulnerability management: CVEs, CVSS, and security advisories](../notes/cryptography/08-defending-linux/vulnerability-management.md) — Equifax, CVE/CVSS/EPSS/KEV, backports, and reading pro security-status.
- [ ] 2026-12-18 — [Secrets management: pass, SOPS, and HashiCorp Vault](../notes/cryptography/08-defending-linux/secrets-management.md) — Uber's leaked key, where secrets leak, and tools from pass to Vault.
- [ ] 2026-12-18 — [Auditing with auditd and file integrity with AIDE](../notes/cryptography/08-defending-linux/auditd-and-aide.md) — The 2011 kernel.org compromise, audit rules, reading events, and AIDE baselines.
- [ ] 2026-12-18 — [Hardening a Linux server](../notes/cryptography/08-defending-linux/hardening-a-linux-server.md) — Mirai and default passwords, hardening layers, kernel settings, and a tested read-only audit.
- [ ] 2026-12-18 — [The Cryptopals challenges and CTF cryptography](../notes/cryptography/07-cryptanalysis/cryptopals-and-ctf-cryptography.md) — What each Cryptopals set teaches, where to practice, and common CTF patterns.
- [ ] 2026-12-18 — [Case studies of implementation failures](../notes/cryptography/07-cryptanalysis/implementation-failure-case-studies.md) — Ten real failures from Debian to xz, their patterns, and a response checklist.
- [ ] 2026-12-18 — [Hash collisions: from MD5 to SHAttered](../notes/cryptography/07-cryptanalysis/hash-collisions-md5-to-shattered.md) — The rogue CA, collision types, the birthday bound, and finding SHA-1 in use.
- [ ] 2026-12-18 — [Padding oracles and chosen-ciphertext attacks](../notes/cryptography/07-cryptanalysis/padding-oracles.md) — The ASP.NET attack, how CBC padding leaks, and a working padding-oracle script.
- [ ] 2026-12-18 — [Side-channel attacks: timing, cache, and power](../notes/cryptography/07-cryptanalysis/side-channel-attacks.md) — TPM-FAIL, side-channel types, constant-time rules, and a tested timing attack.
- [ ] 2026-12-18 — [Brute force and key-space arithmetic](../notes/cryptography/07-cryptanalysis/brute-force-and-key-space.md) — Deep Crack and DES, password entropy, cracking methods, and online versus offline attacks.
- [ ] 2026-12-18 — [PQC migration planning: NIST IR 8547 and CNSA 2.0](../notes/cryptography/06-post-quantum/pqc-migration-planning.md) — Published deadlines, CNSA 2.0 by category, a phased plan, and vendor questions.
- [ ] 2026-12-18 — [Cryptographic inventory and crypto-agility](../notes/cryptography/06-post-quantum/cryptographic-inventory-and-agility.md) — What to record, where crypto hides, and a tested host inventory script.
- [ ] 2026-12-18 — [Hybrid key exchange in TLS and SSH](../notes/cryptography/06-post-quantum/hybrid-key-exchange-tls-ssh.md) — X25519MLKEM768 and mlkem768x25519, the Chrome 124 ClientHello breakage, and troubleshooting.
- [ ] 2026-12-18 — [ML-DSA, SLH-DSA, and post-quantum signatures](../notes/cryptography/06-post-quantum/ml-dsa-slh-dsa-signatures.md) — Rainbow's break, the PQ signature standards and sizes, and an ML-DSA-87 root already on Ubuntu.
- [ ] 2026-12-18 — [ML-KEM (FIPS 203) and lattice-based key exchange](../notes/cryptography/06-post-quantum/ml-kem-lattice-key-exchange.md) — KEMs, learning with errors, parameter sets, KyberSlash, and a tested toy LWE script.
- [ ] 2026-12-18 — [Quantum computing for administrators](../notes/cryptography/06-post-quantum/quantum-computing-for-administrators.md) — Qubits, Shor and Grover, reading quantum headlines, and Mosca's inequality.
- [ ] 2026-12-18 — [DNSSEC](../notes/cryptography/05-protocols-pki/dnssec.md) — Kaminsky, the Slack outage, the chain of trust, and checking validation with dig.
- [ ] 2026-12-18 — [WireGuard and the Noise protocol framework](../notes/cryptography/05-protocols-pki/wireguard-and-noise.md) — Fixed cryptography, cryptokey routing, PSKs for quantum resistance, and reading wg show.
- [ ] 2026-12-18 — [The SSH transport protocol and host keys](../notes/cryptography/05-protocols-pki/ssh-transport-and-host-keys.md) — Terrapin and the xz backdoor, reading ssh -v, host-key trust, and host certificates.
- [ ] 2026-12-18 — [Mutual TLS (mTLS) between services](../notes/cryptography/05-protocols-pki/mutual-tls.md) — Build a lab CA, issue server and client certificates, and require them, with tested results.
- [ ] 2026-12-18 — [The TLS 1.3 handshake, step by step](../notes/cryptography/05-protocols-pki/tls-1-3-handshake.md) — Each handshake message, TLS 1.2 versus 1.3, auditing servers, and a traced local handshake.
- [ ] 2026-12-18 — [GnuPG keys, signing, and the web of trust](../notes/cryptography/04-public-key/gnupg-keys-and-web-of-trust.md) — Key anatomy, trust models, the 2019 SKS flooding attack, and key maintenance.
- [ ] 2026-12-18 — [Digital signatures and what they prove](../notes/cryptography/04-public-key/digital-signatures.md) — The PS3 and SolarWinds lessons, signature algorithms, and signing with OpenSSL and SSH.
- [ ] 2026-12-18 — [Elliptic curves: P-256, X25519, and Ed25519](../notes/cryptography/04-public-key/elliptic-curves.md) — CurveBall, the curves you'll meet, and why Curve25519 became the default.
- [ ] 2026-12-18 — [RSA: keys, encryption, signatures, and padding](../notes/cryptography/04-public-key/rsa.md) — Bleichenbacher and ROBOT, OAEP and PSS, key sizes, and auditing RSA keys.
- [ ] 2026-12-18 — [Diffie-Hellman and ECDH key exchange](../notes/cryptography/04-public-key/diffie-hellman-and-ecdh.md) — Logjam, DH by hand, X25519 with OpenSSL, and forward secrecy.
- [ ] 2026-12-18 — [How Linux stores passwords](../notes/cryptography/03-hashing/linux-password-storage.md) — Read /etc/shadow, identify hash formats, and why passwd and chpasswd can differ.
- [ ] 2026-12-18 — [Key derivation: PBKDF2, HKDF, scrypt, and Argon2](../notes/cryptography/03-hashing/key-derivation-functions.md) — Password stretching versus key expansion, with measured guess costs.
- [ ] 2026-12-18 — [Message authentication codes: HMAC](../notes/cryptography/03-hashing/hmac-message-authentication.md) — Why H(secret||data) failed at Flickr, how HMAC fixes it, and verifying webhooks.
- [ ] 2026-12-18 — [Hash functions: SHA-2, SHA-3, and BLAKE2/3](../notes/cryptography/03-hashing/hash-functions.md) — Hash properties, the Flame MD5 forgery, length extension, and verifying an ISO.
- [ ] 2026-12-18 — [File encryption with age and GnuPG](../notes/cryptography/02-symmetric/file-encryption-with-age-and-gnupg.md) — Encrypt backups to a public key so the sender can't read them, with safe scripting.
- [ ] 2026-12-18 — [Authenticated encryption (AEAD)](../notes/cryptography/02-symmetric/authenticated-encryption-aead.md) — Tags, associated data, nonce strategies, and a tested nonce-reuse recovery.
- [ ] 2026-12-18 — [Stream ciphers and ChaCha20](../notes/cryptography/02-symmetric/stream-ciphers-and-chacha20.md) — From WEP's RC4 failure to ChaCha20, and when it beats AES.
- [ ] 2026-12-18 — [AES and block cipher modes](../notes/cryptography/02-symmetric/aes-and-block-cipher-modes.md) — How AES works, what each mode does, and why Zoom's 2020 ECB mode mattered.
- [ ] 2026-12-18 — [Classical ciphers and frequency analysis](../notes/cryptography/01-foundations/classical-ciphers-and-frequency-analysis.md) — Break Vigenère with the index of coincidence, and see why AES resists it.
- [ ] 2026-12-18 — [The math you need for cryptography](../notes/cryptography/01-foundations/math-for-cryptography.md) — XOR, modular arithmetic, hard problems, key-space arithmetic, and toy RSA.
- [ ] 2026-12-18 — [Randomness and entropy](../notes/cryptography/01-foundations/randomness-and-entropy.md) — The Debian OpenSSL disaster, how the Linux RNG works, and safe random APIs.
- [ ] 2026-12-18 — [Security goals and threat modeling](../notes/cryptography/01-foundations/security-goals-and-threat-modeling.md) — CIA, STRIDE, attacker types, and a one-page threat model for a backup server.
- [ ] 2026-12-18 — [Post-quantum cryptography and the AI question](../notes/cryptography/06-post-quantum/post-quantum-cryptography-and-ai.md) — Separate quantum and AI threats, learn the NIST PQC standards, and check SSH and TLS for hybrid key exchange.
- [ ] 2026-12-18 — [How encryption works](../notes/cryptography/01-foundations/how-encryption-works.md) — Start the cryptography path: security goals, building blocks, cipher modes, and a tamper test.
- [ ] 2026-12-11 — [Case study: containerized simulation environments on a Slurm cluster](../notes/hpc/case-studies/containerized-simulation-environments.md) — A real mentoring project using Apptainer, hybrid MPI, and Open OnDemand.
- [ ] 2026-12-10 — [Anatomy of an HPC cluster](../notes/hpc/01-foundations/anatomy-of-an-hpc-cluster.md) — Start the HPC learning path: node roles, schedulers, storage tiers, and reading `sinfo`.
- [ ] 2026-12-06 — [RAIDZ1, ZFS layouts, and traditional RAID](../notes/file-system/disk/raidz1-zfs-layouts.md) — Compare RAIDZ1/2/3 and mirrors, and ZFS against traditional RAID.
- [ ] 2026-12-01 — [Claude Code setup guide](../notes/ai/statusline/claude-code-statusline-guide/claude-code-statusline-guide.md) — Configure the default model, theme, and a usage status line.
- [ ] 2026-11-29 — [Backup tools quick reference](../notes/backups/backup-tools-quick-reference.md) — Choose and use Restic, Kopia, Borg, Rclone, and Rsync.
- [ ] 2026-11-25 — [Find deleted open files with lsof](../notes/file-system/disk/deleted-open-files.md) — Use lsof to diagnose disk space held by unlinked files.
- [ ] 2026-10-03 — [FFmpeg commands](../notes/applications/ffmpeg.md)
- [ ] 2026-09-21 — [VirtualBox to ESXi migration](../notes/virtualization/virtualbox-to-esxi.md)
- [ ] 2026-04-22 — [Download a Hugging Face model](../notes/applications/ai/download-hf-model.md)
- [ ] 2026-04-20 — [Disable USB storage on Ubuntu](../notes/kernel/devices/disable-usb-storage-on-ubuntu.md)
- [ ] 2026-03-18 — [SSH hardening](../notes/ssh/ssh-hardening.md)
- [ ] 2026-03-18 — [Read systemd logs](../notes/systemd/systemd-logs.md)
- [ ] 2026-03-18 — [APT unattended updates](../notes/packages/apt/unattended-updates.md)
- [ ] 2026-03-18 — [Types of APT updates](../notes/packages/apt/types-of-updates.md)
- [ ] 2026-03-16 — [SSH jump hosts](../notes/ssh/ssh-jumphost.md)
- [ ] 2026-02-23 — [Domain mirroring](../notes/security/encryption/domain-mirroring.md)

## Repository maintenance

- 2026-11-25 — Grouped the notes under topic folders and moved the queue here.
- 2026-11-19 — Started the reading queue. Its initial entries use the latest recorded Git change date for each note and started unchecked because their review status was unknown.
