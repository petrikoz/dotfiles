#!/bin/bash

set -euo pipefail

env_file="$HOME/dotfiles/cron/user/cloud-backup.env"
[[ -f "$env_file" ]] && source "$env_file"

################################################################
# My data
#########
cloud_decrypted="$HOME/Vaults/cloud"
if [[ ! "$(findmnt -M "$cloud_decrypted")" ]]; then
    echo "Please mount encrypted volume to '$cloud_decrypted'"
    exit 1
else
    echo "$(date +'%Y-%m-%d %X') My data: ..."

    echo "$(date +'%Y-%m-%d %X')   to cloud: ..."

    # self config
    rsync -zz --archive "$HOME/.config/rclone" "$cloud_decrypted/soft/"
    echo "$(date +'%Y-%m-%d %X')     .config/rclone"

    # Google Drive
    if rclone -v copy gdrive:Finances "$cloud_decrypted/fin-reports/drive.google.com"; then
        echo "$(date +'%Y-%m-%d %X')     gdrive:Finances"
    else
        echo "$(date +'%Y-%m-%d %X')     WARNING: rclone gdrive failed (exit $?)"
    fi

    echo "$(date +'%Y-%m-%d %X')   to cloud: done"

    echo "$(date +'%Y-%m-%d %X')   to archive: ..."
    cloud_compressed="$HOME/Documents/cloud.tar.zst"
    cd "$HOME/Nextcloud/.encrypted" && tar --absolute-names --auto-compress --create --file="$cloud_compressed" ./
    echo "$(date +'%Y-%m-%d %X')   to archive: done"

    echo "$(date +'%Y-%m-%d %X')   to Dropbox: ..."
    if rclone -v copy "$cloud_compressed" dropbox:; then
        echo "$(date +'%Y-%m-%d %X')   to Dropbox: done"
    else
        echo "$(date +'%Y-%m-%d %X')   WARNING: rclone dropbox failed (exit $?)"
    fi

    rm -f "$cloud_compressed"
    echo "$(date +'%Y-%m-%d %X')   remove temp archive: done"

    echo "$(date +'%Y-%m-%d %X') My data: done"
fi

################################################################
# Backup Nextcloud's data to other clouds
#########################################
cloud_backup_decrypted="$HOME/Vaults/cloud-backup"
if [[ ! "$(findmnt -M "$cloud_backup_decrypted")" ]]; then
    echo "Please mount encrypted volume to '$cloud_backup_decrypted'"
    exit 1
else
    remote="/run/user/$(id -u)/sshmnt/cloud.wormhole"
    if [[ ! "$(findmnt -M "$remote")" ]]; then
      echo "Please mount encrypted volume to '$remote'"
      exit 1
    fi

    echo "$(date +'%Y-%m-%d %X') Cloud backup: ..."

    echo "$(date +'%Y-%m-%d %X')   cloud.wormhole: ..."

    nextcloud_decrypted="$cloud_backup_decrypted/nextcloud"
    mkdir -m 700 -p "$nextcloud_decrypted"

    rsync="rsync -zz --archive"

    echo "$(date +'%Y-%m-%d %X')     config/config.php: ..."
    $rsync "$remote/config/config.php" "$nextcloud_decrypted"
    echo "$(date +'%Y-%m-%d %X')     config/config.php: done"

    echo "$(date +'%Y-%m-%d %X')     data/nextcloud*.pg-dump: ..."
    $rsync --include="nextcloud*.pg-dump" --exclude="*" "$remote/data/" "$nextcloud_decrypted"
    echo "$(date +'%Y-%m-%d %X')     data/nextcloud*.pg-dump: done"

    echo "$(date +'%Y-%m-%d %X')   to archive: ..."
    nextcloud_backup_file="$cloud_backup_decrypted/nextcloud_$(date +'%Y-%m-%d').tar.zst"
    cd "$nextcloud_decrypted" && tar --absolute-names --auto-compress --create --file="$nextcloud_backup_file" ./
    echo "$(date +'%Y-%m-%d %X')   to archive: done"

    echo "$(date +'%Y-%m-%d %X')   remove old archives: ..."
    find "$cloud_backup_decrypted" -maxdepth 1 -type f -name '*.tar.zst' -printf '%T@ %p\n' \
      | sort -nr \
      | tail -n +5 \
      | cut -d' ' -f2- \
      | while IFS= read -r f; do rm -f -- "$f"; done
    echo "$(date +'%Y-%m-%d %X')   remove old archives: done"

    echo "$(date +'%Y-%m-%d %X')   cloud.wormhole: done"

    echo "$(date +'%Y-%m-%d %X')   to archive: ..."
    backup_uncompressed="$HOME/cloud-backup/.encrypted"
    chown -R "$USER":"$USER" "$backup_uncompressed"

    backup_archive_name="cloud-backup.tar.zst"
    backup_compressed="$HOME/Documents/$backup_archive_name"
    cd "$backup_uncompressed" && tar --absolute-names --auto-compress --create --file="$backup_compressed" ./
    echo "$(date +'%Y-%m-%d %X')   to archive: done"

    backup_to_uisi="$HOME/Nextcloud-Uisi/$backup_archive_name"
    echo "$(date +'%Y-%m-%d %X')      archive to Uisi: ..."
    mv "$backup_compressed" "$backup_to_uisi"
    echo "$(date +'%Y-%m-%d %X')      archive to Uisi: done"

    echo "$(date +'%Y-%m-%d %X')      archive to Yandex Disk: ..."
    if rclone -v copy "$backup_to_uisi" yandex:; then
        echo "$(date +'%Y-%m-%d %X')      archive to Yandex Disk: done"
    else
        echo "$(date +'%Y-%m-%d %X')      WARNING: rclone yandex failed (exit $?)"
    fi

    echo "$(date +'%Y-%m-%d %X')      archive to Mail.ru Cloud: ..."
    if rclone -v copy "$backup_to_uisi" mailru:; then
        echo "$(date +'%Y-%m-%d %X')      archive to Mail.ru Cloud: done"
    else
        echo "$(date +'%Y-%m-%d %X')      WARNING: rclone mailru failed (exit $?)"
    fi

    echo "$(date +'%Y-%m-%d %X') Cloud backup: done"
fi
