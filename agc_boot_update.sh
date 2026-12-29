#!/system/bin/sh
# AGC (com.samsung.android.ruler) boot self-update and dirty-flash sync.
#
# The AGC build is protected by PairIP: its libpairipcore SIGSEGVs
# (SEGV_ACCERR) whenever the APK runs from the /system install context.
# Verified 2026-10-21 on this ROM: identical APK bytes install and run fine
# once PackageManager records an UPDATE of the system package (code + extracted
# libs under /data/app), and crash 100% of the time as the bare /system install.
#
# Behavior on every boot (sys.boot_completed=1, u:r:shell:s0):
#   - Bounds /data/local/tmp/agc_boot_update.log to prevent unbounded growth.
#   - Compares md5sum of /system/app/AGC/AGC.apk against the active /data/app
#     base.apk so dirty-flashed ROM updates shipping a newer AGC.apk always
#     reinstall instead of staying stuck on the previous APK.
#   - If `pm install -r` fails due to a signing certificate rotation
#     (INSTALL_FAILED_UPDATE_INCOMPATIBLE / signatures do not match), removes
#     the stale /data/app update and retries `pm install -r` cleanly.
#   - Pre-grants runtime permissions so first launch needs zero prompts.

LOG=/data/local/tmp/agc_boot_update.log
PKG=com.samsung.android.ruler
SRC=/system/app/AGC/AGC.apk
MAX_LOG_BYTES=65536

# Bound log file size across reboots.
if [ -f "$LOG" ]; then
  log_bytes="$(wc -c <"$LOG" 2>/dev/null | tr -dc '0-9')"
  if [ -n "$log_bytes" ] && [ "$log_bytes" -gt "$MAX_LOG_BYTES" ] 2>/dev/null; then
    tail -n 100 "$LOG" >"${LOG}.tmp" 2>/dev/null && mv "${LOG}.tmp" "$LOG" 2>/dev/null || true
  fi
fi

now() { date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "$(now) agc_boot_update: $*" >>"$LOG" 2>/dev/null; }

if [ ! -f "$SRC" ]; then
  log "source APK missing: $SRC"
  exit 1
fi

src_md5="$(md5sum "$SRC" 2>/dev/null | awk '{print $1}')"
p="$(pm path "$PKG" 2>/dev/null | head -n1)"
log "enter (path=$p src_md5=$src_md5)"

case "$p" in
  package:/data/app/*)
    inst="${p#package:}"
    inst_md5="$(md5sum "$inst" 2>/dev/null | awk '{print $1}')"
    if [ -n "$src_md5" ] && [ "$src_md5" = "$inst_md5" ]; then
      log "already up to date ($inst md5=$inst_md5); nothing to do"
      exit 0
    fi
    log "update needed (installed=$inst_md5 != system=$src_md5); reinstalling"
    ;;
  package:/system/app/AGC/AGC.apk|"package:$SRC")
    log "bare /system install detected; promoting to /data/app"
    ;;
  "")
    log "package not registered; installing fresh from $SRC"
    ;;
  *)
    log "unexpected package state ($p); attempting reinstall"
    ;;
esac

out="$(pm install -r "$SRC" 2>&1)"
rc=$?
log "pm install rc=$rc out=$(echo "$out" | tr '\n' ' ')"

if [ "$rc" -ne 0 ]; then
  case "$out" in
    *INSTALL_FAILED_UPDATE_INCOMPATIBLE*|*signatures\ do\ not\ match*|*INSTALL_FAILED_VERSION_DOWNGRADE*)
      log "signature/version mismatch on $PKG; removing stale update and retrying"
      pm uninstall-system-updates "$PKG" >>"$LOG" 2>&1 || pm uninstall "$PKG" >>"$LOG" 2>&1 || true
      out="$(pm install -r -d "$SRC" 2>&1)"
      rc=$?
      log "retry pm install rc=$rc out=$(echo "$out" | tr '\n' ' ')"
      ;;
  esac
fi

log "post-install path=$(pm path "$PKG" 2>/dev/null | head -n1)"

if [ "$rc" -eq 0 ]; then
  # Best-effort runtime pre-grants so the first launch needs no prompts.
  # Non-runtime permissions fail harmlessly (|| true).
  for perm in \
      android.permission.CAMERA \
      android.permission.RECORD_AUDIO \
      android.permission.ACCESS_FINE_LOCATION \
      android.permission.ACCESS_COARSE_LOCATION \
      android.permission.READ_MEDIA_IMAGES \
      android.permission.READ_MEDIA_VIDEO \
      android.permission.READ_EXTERNAL_STORAGE \
      android.permission.WRITE_EXTERNAL_STORAGE \
      android.permission.POST_NOTIFICATIONS \
      android.permission.HIGH_SAMPLING_RATE_SENSORS; do
    pm grant "$PKG" "$perm" >/dev/null 2>&1 || true
  done
  log "pre-grants done"
fi
exit "$rc"
