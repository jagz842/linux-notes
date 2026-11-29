# Backup tools quick reference

Added: 2026-11-29

Topic: backups

Status: to-review

## Choose a tool

| Tool | Best fit | Systems | Example storage targets | Interface |
| --- | --- | --- | --- | --- |
| Restic | General-purpose encrypted snapshot backups | Linux, macOS, Windows | Local, SFTP, S3, Backblaze B2, rclone | CLI |
| Kopia | Encrypted snapshots with a graphical interface | Linux, macOS, Windows | Local, SFTP, S3, Backblaze B2, Google Drive | CLI, desktop and web UI |
| BorgBackup | Deduplicated backups for Unix servers | Linux, macOS, BSD | Local, remote server over SSH | CLI |
| Rclone | Copying or syncing files to cloud storage | Linux, macOS, Windows | Google Drive, OneDrive, Dropbox, S3 and many others | CLI, web UI |
| Rsync | Local or SSH file transfers and mirrors | Linux, macOS; Windows via WSL | Local, remote server over SSH | CLI |

## Concepts

- **Snapshots or archives:** Restic, Kopia and Borg retain versions of backed-up data so you can restore an earlier state. Files changing during a backup may not represent one consistent instant; use application-consistent dumps or filesystem snapshots for live databases.
- **Deduplication:** These snapshot tools reuse identical data chunks between backups, reducing storage use.
- **Copy versus mirror:** Rclone `copy` leaves destination-only files in place, but can overwrite changed files. Rclone `sync` and rsync `--delete` remove destination files absent from the source. A mirror alone does not preserve history after a deletion or overwrite.

## Commands

Examples use placeholder paths and assume each tool is installed. Keep the repository or destination outside the source directory, on independent storage. Supply repository passwords securely when prompted. Check the tool's version and documentation before using these commands; they have not been tested in this repository.

### Restic

```bash
restic -r /path/to/backup init
restic -r /path/to/backup backup /path/to/my-files
restic -r /path/to/backup snapshots
restic -r /path/to/backup restore latest --target /path/to/restore
```

Restoring recreates the backed-up path under the target. Check the restored files before relying on them. Preview retention, then apply it:

```bash
restic -r /path/to/backup forget --keep-daily 7 --keep-weekly 4 --dry-run
restic -r /path/to/backup forget --keep-daily 7 --keep-weekly 4 --prune
```

This keeps the latest snapshot in each of the last seven daily and four weekly periods containing snapshots; periods can overlap and gaps can span more than seven days or four weeks. `forget` removes snapshot references and `--prune` removes unreferenced data. Review the default snapshot grouping and the preview, especially in shared repositories.

### Kopia

```bash
kopia repository create filesystem --path=/path/to/backup
kopia snapshot create /path/to/my-files
kopia snapshot list
kopia server start --ui
```

The server command starts the web UI; follow its authentication and address instructions. Kopia also has a desktop application. Restore through the UI or consult the [restore documentation](https://kopia.io/docs/getting-started/#restoring-filesdirectories-from-snapshots).

### BorgBackup

These commands use **Borg 1.x** syntax. Borg 2 changes the command syntax; check `borg --version` and the documentation for your installed version. Use a unique archive name for each run.

```bash
borg init --encryption=repokey /path/to/backup
borg create /path/to/backup::'{now:%Y-%m-%d_%H-%M-%S}' /path/to/my-files
borg list /path/to/backup
```

To test recovery, create an empty restore directory, change into it, and extract an archive by its listed name:

```bash
mkdir -p /path/to/restore
cd /path/to/restore
borg extract /path/to/backup::ARCHIVE_NAME
```

Extraction recreates archive paths relative to the current directory. Preserve the passphrase and export the repository key as described in the Borg documentation.

### Rclone

```bash
rclone config
rclone copy /path/to/my-files remote:BackupFolder
rclone sync /path/to/my-files remote:BackupFolder --dry-run
rclone sync /path/to/my-files remote:BackupFolder
```

Configure `remote` for your provider first. Inspect the dry run: `sync` deletes destination-only files. Provider versioning or a separate snapshot backup can protect earlier versions.

### Rsync

```bash
rsync -avn --delete /path/to/my-files/ /path/to/backup/
rsync -av --delete /path/to/my-files/ /path/to/backup/
rsync -avnz --delete /path/to/my-files/ user@server:/path/to/backup/
rsync -avz --delete /path/to/my-files/ user@server:/path/to/backup/
```

The `-n` commands preview changes; inspect deletions before running the corresponding command without `-n`. `-a` enables archive mode, `-v` lists activity, and `-z` compresses transfer data. Add `--progress` for per-file progress. The source's trailing slash copies its contents into the destination. Archive mode does not include every metadata type, such as ACLs and extended attributes, unless separately requested and supported.

## Backup habits

1. Follow the 3-2-1 rule: keep three copies, on two different kinds of media, with one offsite.
2. Store repository passwords securely, separately from the backup. Losing the password or required encryption key can make the backup unrecoverable.
3. Regularly restore files to a separate location and verify their contents. Check backup job failures and repository health as well.

## Sources and related notes

- [Restic manual: removing snapshots](https://restic.readthedocs.io/en/stable/060_forget.html)
- [Kopia getting started](https://kopia.io/docs/getting-started/) and [server options](https://kopia.io/docs/reference/command-line/common/server-start/)
- [Borg 1.x quick start](https://borgbackup.readthedocs.io/en/stable/quickstart.html) and [Borg 2 changes](https://borgbackup.readthedocs.io/en/latest/changes.html)
- [Rclone sync](https://rclone.org/commands/rclone_sync/)
- [Rsync manual](https://download.samba.org/pub/rsync/rsync.1)
- [Linux server backup options](README.md)
