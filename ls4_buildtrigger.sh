#!/usr/bin/env bash
#
# LS4 Automated CI/CD Image Build Script
#
# Jenkins / SSH safe version
#
# IMPORTANT:
# Do NOT use "set -u" / "set -o nounset".
# The LS4 envsetup.sh / build functions may reference unset
# positional parameters such as $1.
#

# ============================================================
# SHELL OPTIONS
# ============================================================

set -Eeo pipefail


# ============================================================
# LOGGING HELPERS
# ============================================================

log_info() {
    echo "[INFO] $*"
}

log_warn() {
    echo "[WARN] $*" >&2
}

log_error() {
    echo "[ERROR] $*" >&2
}


# ============================================================
# SCRIPT PATH
#
# Do NOT use pwd here.
# Jenkins may execute the script from a different directory.
# ============================================================

SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"


# ============================================================
# ERROR HANDLER
# ============================================================

trap '
    rc=$?
    echo
    log_error "=========================================="
    log_error "COMMAND FAILED"
    log_error "Exit Code : ${rc}"
    log_error "Line      : ${LINENO}"
    log_error "Command   : ${BASH_COMMAND}"
    log_error "PWD       : $(pwd)"
    log_error "User      : $(whoami)"
    log_error "HOME      : ${HOME:-NOT_SET}"
    log_error "PATH      : ${PATH:-NOT_SET}"
    log_error "=========================================="
    exit "$rc"
' ERR


# ============================================================
# RUNTIME POSITIONAL ARGUMENTS
# ============================================================

SDK_DIR="${1:-}"
MACHINE="${2:-}"
DISTRO="${3:-}"
BUILD_TARGET="${4:-}"
VERSION_NUMBER="${5:-}"
NORMAL_DTB="${6:-}"
RECOVERY_DTB="${7:-}"
KEY_PATH="${8:-}"
SVN_USER="${9:-svnadmin}"
SVN_PASS="${10:-M@ster123}"
BUILD_TRIGGERED_BY="${11:-Jenkins_CI}"
WITH_RECOVERY="${12:-false}"


# ============================================================
# BASIC ENVIRONMENT INFORMATION
# ============================================================

#log_info "=========================================="
#log_info " LS4 BUILD ENVIRONMENT"
#log_info "=========================================="

#log_info "Date       : $(date)"
#log_info "User       : $(whoami)"
#log_info "UID        : $(id)"
#log_info "Host       : $(hostname)"
#log_info "HOME       : ${HOME:-NOT_SET}"
#log_info "SHELL      : ${SHELL:-NOT_SET}"
#log_info "PWD        : $(pwd)"
#log_info "SCRIPT     : ${SCRIPT_PATH}"
#log_info "PATH       : ${PATH:-NOT_SET}"
#log_info "SSH        : ${SSH_CONNECTION:-NOT_SSH}"

log_info "=========================================="


# ============================================================
# INPUT VALIDATION
# ============================================================

if [[ -z "$SDK_DIR" ||
      -z "$MACHINE" ||
      -z "$DISTRO" ||
      -z "$BUILD_TARGET" ||
      -z "$VERSION_NUMBER" ||
      -z "$NORMAL_DTB" ||
      -z "$RECOVERY_DTB" ||
      -z "$KEY_PATH" ]]; then

    log_error "Missing required positional arguments!"

    echo
    echo "Usage:"
    echo
    echo "$0 <SDK_DIR> <MACHINE> <DISTRO> <BUILD_TARGET> <VERSION_NUMBER> <NORMAL_DTB> <RECOVERY_DTB> <KEY_PATH> [SVN_USER] [SVN_PASS] [TRIGGERED_BY] [WITH_RECOVERY]"
    echo

    exit 1
fi

# ------------------------------------------------------------
# Optional recovery build flag
# ------------------------------------------------------------

case "${WITH_RECOVERY,,}" in
    true|1|yes)
        WITH_RECOVERY="true"
        ;;
    false|0|no|"")
        WITH_RECOVERY="false"
        ;;
    *)
        log_error "Invalid WITH_RECOVERY value: '${WITH_RECOVERY}'. Use true or false."
        exit 1
        ;;
esac


# ============================================================
# BUILD CONFIGURATION
# ============================================================

log_info "=========================================="
log_info " BUILD CONFIGURATION"
log_info "=========================================="
log_info "SDK DIR       : ${SDK_DIR}"
log_info "MACHINE       : ${MACHINE}"
log_info "DISTRO        : ${DISTRO}"
log_info "BUILD TARGET  : ${BUILD_TARGET}"
log_info "VERSION       : ${VERSION_NUMBER}"
log_info "NORMAL DTB    : ${NORMAL_DTB}"
log_info "RECOVERY DTB  : ${RECOVERY_DTB}"
log_info "KEY PATH      : ${KEY_PATH}"
log_info "TRIGGERED BY  : ${BUILD_TRIGGERED_BY}"
log_info "WITH RECOVERY : ${WITH_RECOVERY}"
log_info "SCRIPT PATH   : ${SCRIPT_PATH}"
log_info "=========================================="


# ============================================================
# FW VERSION PATH
# ============================================================

if [[ "$DISTRO" == "bist-generic" ]]; then

    FWVERSION_PATH="/home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/rtk_sdk_ameba-6_6_30/build_rtl8730elh-va7-bist-generic/tmp/work/rtl8730elh_va7-rtk-linux-gnueabi/ameba-image-core/1.0/rootfs/etc/fwVersion.conf"

else

    FWVERSION_PATH="/home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/rtk_sdk_ameba-6_6_30/build_rtl8730elh-va7-libre-generic/tmp/work/rtl8730elh_va7-rtk-linux-gnueabi/ameba-image-core/1.0/rootfs/etc/fwVersion.conf"

fi


# ============================================================
# IMAGE PACK KEY
# ============================================================

export LIBRE_IMG_PACK_KEY="fe7cbec600e785449050739e3ffc95d5f9dc677f332510cb3477b5e44f8326ba"

log_info "LIBRE_IMG_PACK_KEY: ${LIBRE_IMG_PACK_KEY}"


# ============================================================
# FAILURE EMAIL HELPER
# ============================================================

die() {

    local error_msg="$1"

    log_error "$error_msg"

    if [[ -f "$SCRIPT_PATH/sendemail_auto.py" ]]; then

        log_info "Sending failure notification email..."

        python3 "$SCRIPT_PATH/sendemail_auto.py" \
            "LS4_Build" \
            "Failed" \
            "" \
            "LS4 Build Failed!\n\nError Details:\n${error_msg}\n\nBuild Configuration:\nMachine: ${MACHINE}\nDistro: ${DISTRO}\nTarget: ${BUILD_TARGET}\nVersion: ${VERSION_NUMBER}" \
            "${APP_SVN_VERSION:-Unknown}" \
            "$VERSION_NUMBER" \
            "$BUILD_TRIGGERED_BY" \
            "$MACHINE" \
            "$DISTRO" \
            "$BUILD_TARGET" \
            "$NORMAL_DTB" \
            "$RECOVERY_DTB" \
            "N/A" || true

    else

        log_warn "sendemail_auto.py not found:"
        log_warn "$SCRIPT_PATH/sendemail_auto.py"

    fi

    exit 1
}


# ============================================================
# CHECK REQUIRED COMMANDS
# ============================================================

log_info "Checking required commands..."


if ! command -v bash >/dev/null 2>&1; then
    die "bash command not found."
fi


if ! command -v svn >/dev/null 2>&1; then
    die "svn command not found. PATH=${PATH}"
fi

log_info "svn     : $(command -v svn)"


if ! command -v python3 >/dev/null 2>&1; then
    die "python3 command not found. PATH=${PATH}"
fi

log_info "python3 : $(command -v python3)"


if ! command -v zip >/dev/null 2>&1; then
    die "zip command not found. PATH=${PATH}"
fi

log_info "zip     : $(command -v zip)"


# ============================================================
# CHECK SDK DIRECTORY
# ============================================================

if [[ ! -d "$SDK_DIR" ]]; then
    die "Target workspace directory does not exist: $SDK_DIR"
fi

if [[ ! -r "$SDK_DIR" ]]; then
    die "Target workspace directory is not readable: $SDK_DIR"
fi


# ============================================================
# 1. SVN CLEANUP / REVERT / UPDATE
# ============================================================

log_info "=========================================="
log_info "[1/5] SVN CLEANUP / UPDATE"
log_info "=========================================="


cd "$SDK_DIR"

log_info "SVN working directory: $(pwd)"


# ------------------------------------------------------------
# SVN flags
# ------------------------------------------------------------

SVN_FLAGS=(
    "--non-interactive"
    "--trust-server-cert-failures=unknown-ca,cn-mismatch,expired,not-yet-valid,other"
)


# ------------------------------------------------------------
# SVN authentication
# ------------------------------------------------------------

SVN_AUTH=()

if [[ -n "$SVN_USER" && -n "$SVN_PASS" ]]; then

    log_info "SVN username supplied."

    SVN_AUTH=(
        "--username=$SVN_USER"
        "--password=$SVN_PASS"
    )

else

    log_info "SVN credentials not supplied."
    log_info "Using configured SVN credentials."

fi


# ------------------------------------------------------------
# SVN cleanup
# ------------------------------------------------------------

log_info "Running svn cleanup..."

svn cleanup . ||
    die "SVN cleanup failed."


# ------------------------------------------------------------
# SVN revert
# ------------------------------------------------------------

log_info "Running svn revert..."

svn revert . -R ||
    die "SVN revert failed."


# ------------------------------------------------------------
# Remove untracked files
# ------------------------------------------------------------

log_info "Checking for untracked SVN files..."

svn status |
    awk '/^\?/ {sub(/^\? +/, ""); print}' |
    grep -vE "^output" |
    xargs -d '\n' --no-run-if-empty svn delete --force || true


# ------------------------------------------------------------
# SVN update
# ------------------------------------------------------------

log_info "Running svn update..."

svn update . "${SVN_FLAGS[@]}" "${SVN_AUTH[@]}" ||
    die "SVN update failed. Please check SVN credentials/network/server."


log_info "SVN update completed successfully."

#SKIP_REVISION
    

#MERGE_REVISIONS
    
    
#EXTERNAL_REVISION
 
    
    
#UPDATE_FILES_FROM_SPECIFIC_REVISION


#APPLY PATCH


#COPY FILES



# ============================================================
# 2. GET SVN REVISION
# ============================================================

log_info "=========================================="
log_info "[2/5] GET SVN REVISION"
log_info "=========================================="


APP_SVN_VERSION="$(
    svn info . |
    awk '/Last Changed Rev:/ {print $4}'
)"


if [[ -z "$APP_SVN_VERSION" ]]; then
    die "Unable to determine SVN revision."
fi


log_info "Application SVN Revision: ${APP_SVN_VERSION}"



# ============================================================
# OPTIONAL RECOVERY BUILD
# ============================================================



if [[ "${WITH_RECOVERY}" == "true" ]]; then

    log_info "=========================================="
    log_info "OPTIONAL RECOVERY BUILD ENABLED"
    log_info "=========================================="

    # Recovery uses its own MACHINE/DISTRO/build directory.
    # Run it in a subshell: sourcing recovery envsetup.sh must not
    # contaminate the selected application/BIST environment below.
    (
        RECOVERY_MACHINE="rtl8730elh"
        RECOVERY_DISTRO="recovery"
        RECOVERY_BUILD_TARGET="mrecovery"
        RECOVERY_BUILD_DIR="build_${RECOVERY_MACHINE}-${RECOVERY_DISTRO}"

        log_info "Recovery MACHINE     : ${RECOVERY_MACHINE}"
        log_info "Recovery DISTRO      : ${RECOVERY_DISTRO}"
        log_info "Recovery BUILD_DIR   : ${RECOVERY_BUILD_DIR}"
        log_info "Recovery BUILD_TARGET: ${RECOVERY_BUILD_TARGET}"

        cd "${SDK_DIR}" || exit 1
        export ZSH_NAME=""

        if [[ ! -f "./envsetup.sh" ]]; then
            log_error "envsetup.sh not found for recovery build in $(pwd)"
            exit 1
        fi

        log_info "Sourcing recovery build environment..."


        if source ./envsetup.sh <<< "3";then

            log_info "Recovery envsetup.sh completed successfully."
        else
            rc=$?
            log_error "Recovery envsetup.sh failed with exit code ${rc}"
            exit "${rc}"
        fi
        cd "$SDK_DIR/build_rtl8730elh-recovery/" 
        echo "PATH: $PWD"
        
        echo "Copy all the downloads to source"
        cp -a /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/recovery/downloads /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/rtk_sdk_ameba-6_6_30/build_rtl8730elh-recovery/downloads/

        log_info "Building recovery target: ${RECOVERY_BUILD_TARGET}"
        if ! mrecovery; then
            log_warn "Initial recovery build failed; enabling commercial license flag."

            if [[ ! -f conf/local.conf ]]; then
                log_error "conf/local.conf not found in recovery build directory."
                exit 1
            fi

            echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf

            if ! mrecovery; then
                log_error "Recovery build (mrecovery) failed after retry."
                exit 1
            fi
        else
            cd $SDK_DIR
            # Copy recovery files
            SOURCE_DIR="$SDK_DIR/build_rtl8730elh-recovery/tmp/deploy/images/rtl8730elh-recovery"
            DEST_DIR="$SDK_DIR/sources/libre/pre_built"

            cp -f "$SOURCE_DIR/kernel_recovery.img" "$DEST_DIR/"
            cp -f "$SOURCE_DIR/rtl8730elh-va7-recovery.dtb" "$DEST_DIR/"
            cp -f "$SOURCE_DIR/rtl8730elh-va8-recovery.dtb" "$DEST_DIR/"

            echo "Recovery files copied successfully."

            log_info "Recovery build finished. Returning to selected ${DISTRO} build environment."
        fi
        

        log_info "Recovery build completed successfully."
    ) || die "Recovery build failed. Main application/BIST build will not start."
       

fi


# ============================================================
# 3. BUILD ENVIRONMENT
# ============================================================

log_info "=========================================="
log_info "[3/5] BUILD ENVIRONMENT"
log_info "=========================================="


BUILD_DIR="build_${MACHINE}-${DISTRO}"

export ZSH_NAME=""


# ------------------------------------------------------------
# Check envsetup.sh
# ------------------------------------------------------------

if [[ ! -f "./envsetup.sh" ]]; then

    die "envsetup.sh not found in $(pwd)"

fi


log_info "Using envsetup.sh:"
log_info "$(pwd)/envsetup.sh"


log_info "Environment BEFORE envsetup.sh:"
log_info "HOME=${HOME:-NOT_SET}"
log_info "PATH=${PATH:-NOT_SET}"


# ------------------------------------------------------------
# IMPORTANT:
#
# DO NOT enable "set -u".
#
# envsetup.sh line 291 accesses $1 and other build functions
# may also access unset variables.
# ------------------------------------------------------------

log_info "Sourcing envsetup.sh..."


source "./envsetup.sh" \
    -m "${MACHINE}" \
    -d "${DISTRO}" \
    -b "${BUILD_DIR}"


ENVSETUP_RC=$?


if [[ "$ENVSETUP_RC" -ne 0 ]]; then

    die "envsetup.sh failed with exit code ${ENVSETUP_RC}"

fi


log_info "envsetup.sh completed successfully."

echo "Copy all the download to sources"
if [[ "$DISTRO" == "libre-generic" ]]; then
    cp -a /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/app/downloads \
          /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/rtk_sdk_ameba-6_6_30/build_rtl8730elh-va7-libre-generic/

elif [[ "$DISTRO" == "bist-generic" ]]; then
    cp -a /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/bist/downloads \
          /home/librebuildls10/Documents/production_builds/ls4_rtk_sdk/rtk_sdk_ameba-6_6_30/build_rtl8730elh-va7-libre-generic/

fi
   
# ------------------------------------------------------------
# BIST platform
# ------------------------------------------------------------

if [[ "$DISTRO" == "bist-generic" ]]; then

    export HW_PLATFORM="LS4-VP1.0"

    log_info "HW_PLATFORM=${HW_PLATFORM}"

fi


# ------------------------------------------------------------
# Version
# ------------------------------------------------------------

export LS_CURRENT_VERSION_NUMBER="${VERSION_NUMBER}"

log_info "LS_CURRENT_VERSION_NUMBER=${LS_CURRENT_VERSION_NUMBER}"


# ------------------------------------------------------------
# Environment after envsetup
# ------------------------------------------------------------

log_info "Environment AFTER envsetup.sh:"
log_info "PATH=${PATH}"


# ------------------------------------------------------------
# Check m
# ------------------------------------------------------------

if ! command -v m >/dev/null 2>&1; then

    die "'m' command/function is NOT available after sourcing envsetup.sh."

fi


log_info "m command available."


# ------------------------------------------------------------
# Check msecure
# ------------------------------------------------------------

if command -v msecure >/dev/null 2>&1; then

    log_info "msecure: $(command -v msecure)"

else

    log_warn "'msecure' is not currently available."

fi


# ============================================================
# CLEAN BUILD
# ============================================================

log_info "=========================================="
log_info "CLEANING TARGET"
log_info "=========================================="


log_info "Cleaning target: ${BUILD_TARGET}"


m clean ||
    die "m clean failed."


log_info "Clean completed successfully."


# ============================================================
# COMPILE
# ============================================================

log_info "=========================================="
log_info "COMPILING TARGET"
log_info "=========================================="


log_info "Build Target: ${BUILD_TARGET}"


case "$BUILD_TARGET" in

    m)

        log_info "Running: m"

        if ! m; then

            log_warn "Initial m build failed."

            log_info "Adding commercial license flag..."

            echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf

            log_info "Retrying m..."

            m ||
                die "Application build (m) failed."

        fi

        ;;


    mbist)

        log_info "Running: mbist"

        if ! mbist; then

            log_warn "Initial mbist build failed."

            log_info "Adding commercial license flag..."

            echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf

            log_info "Retrying mbist..."

            mbist ||
                die "BIST build (mbist) failed."

        fi

        ;;


    mrecovery)

        log_info "Running: mrecovery"

        if ! mrecovery; then

            log_warn "Initial mrecovery build failed."

            log_info "Adding commercial license flag..."

            echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf

            log_info "Retrying mrecovery..."

            mrecovery ||
                die "Recovery build (mrecovery) failed."

        fi

        ;;


    *)

        log_info "Running custom build target:"
        log_info "${BUILD_TARGET}"

        if ! eval "$BUILD_TARGET"; then

            log_warn "Initial custom target build failed."

            log_info "Adding commercial license flag..."

            echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf

            log_info "Retrying custom target..."

            eval "$BUILD_TARGET" ||
                die "Custom target build failed."

        fi

        ;;

esac


log_info "Build target completed successfully."


# ============================================================
# 4. SECURE IMAGE GENERATION
# ============================================================

log_info "=========================================="
log_info "[4/5] SECURE IMAGE GENERATION"
log_info "=========================================="


if ! command -v msecure >/dev/null 2>&1; then

    die "'msecure' command/function not found after envsetup.sh."

fi


log_info "msecure command: $(command -v msecure)"


log_info "Normal DTB   : ${NORMAL_DTB}"
log_info "Recovery DTB : ${RECOVERY_DTB}"
log_info "Key Path     : ${KEY_PATH}"


if [[ ! -e "$KEY_PATH" ]]; then

    die "Key path does not exist: $KEY_PATH"

fi


msecure \
    "${NORMAL_DTB}" \
    "${RECOVERY_DTB}" \
    "${KEY_PATH}" ||
    die "msecure image generation failed."


log_info "Secure image generation completed successfully."


# ============================================================
# 5. ARCHIVE ARTIFACTS
# ============================================================

log_info "=========================================="
log_info "[5/5] ARCHIVING ARTIFACTS"
log_info "=========================================="


# ------------------------------------------------------------
# Output path
# ------------------------------------------------------------

MANUAL_BUILD_PATH="/media/librebuildls10/Volume13/LSBuilds_QA/ManualBuilds/LS4_Builds"


# ------------------------------------------------------------
# Check filesystem
# ------------------------------------------------------------

log_info "Checking output filesystem..."


if [[ ! -d "/media/librebuildls10/Volume13" ]]; then

    die "/media/librebuildls10/Volume1 is not mounted or does not exist."

fi


if ! df -h "/media/librebuildls10/Volume13" >/dev/null 2>&1; then

    die "Unable to access filesystem /media/librebuildls10/Volume1."

fi


# ------------------------------------------------------------
# Create base output directory
# ------------------------------------------------------------

if [[ ! -d "$MANUAL_BUILD_PATH" ]]; then

    log_info "Creating output directory:"
    log_info "$MANUAL_BUILD_PATH"

    mkdir -p "$MANUAL_BUILD_PATH" ||
        die "Failed to create output directory: $MANUAL_BUILD_PATH"

fi


# ------------------------------------------------------------
# Check write access
# ------------------------------------------------------------

if [[ ! -w "$MANUAL_BUILD_PATH" ]]; then

    die "Output directory is not writable: $MANUAL_BUILD_PATH"

fi


# ------------------------------------------------------------
# Build output name
# ------------------------------------------------------------

BUILD_DATE="$(date '+%Y%m%d_%H%M%S')"


if [[ "$DISTRO" == "bist-generic" ]]; then

    OUTDIR_NAME="LS4_Build_Bist_${VERSION_NUMBER}_${APP_SVN_VERSION}_${BUILD_DATE}"

else

    OUTDIR_NAME="LS4_Build_${VERSION_NUMBER}_${APP_SVN_VERSION}_${BUILD_DATE}"

fi


TARGET_OUT_DIR="${MANUAL_BUILD_PATH}/${OUTDIR_NAME}"


log_info "Target output directory:"
log_info "${TARGET_OUT_DIR}"


# ------------------------------------------------------------
# Create target output directory
# ------------------------------------------------------------

mkdir -p "$TARGET_OUT_DIR" ||
    die "Failed to create target output directory: $TARGET_OUT_DIR"


# ============================================================
# GENERATED ARTIFACT DIRECTORY
# ============================================================

GENERATED_ARTIFACT_DIR="${SDK_DIR}/${VERSION_NUMBER}"


log_info "Generated artifact directory:"
log_info "${GENERATED_ARTIFACT_DIR}"


if [[ ! -d "$GENERATED_ARTIFACT_DIR" ]]; then

    log_warn "Generated folder not found:"
    log_warn "$GENERATED_ARTIFACT_DIR"

else

    # --------------------------------------------------------
    # Create image ZIP
    # --------------------------------------------------------

    if [[ -d "$GENERATED_ARTIFACT_DIR/image" ]]; then

        log_info "Creating image.zip..."

        (
            cd "$GENERATED_ARTIFACT_DIR"

            shopt -s nullglob

            IMAGE_FILES=(image/*)

            if [[ ${#IMAGE_FILES[@]} -gt 0 ]]; then

                zip -q -r \
                    "image.zip" \
                    "${IMAGE_FILES[@]}"

            else

                log_warn "image directory is empty."

            fi

            shopt -u nullglob

        ) ||
            die "Failed to create image.zip."

    else

        log_warn "Image directory not found."

    fi


    # --------------------------------------------------------
    # Create secure image ZIP
    # --------------------------------------------------------

    if [[ -d "$GENERATED_ARTIFACT_DIR/secure_image" ]]; then

        log_info "Creating secure_image.zip..."

        (
            cd "$GENERATED_ARTIFACT_DIR"

            shopt -s nullglob

            SECURE_FILES=(secure_image/*)

            if [[ ${#SECURE_FILES[@]} -gt 0 ]]; then

                zip -q -r \
                    "secure_image.zip" \
                    "${SECURE_FILES[@]}"

            else

                log_warn "secure_image directory is empty."

            fi

            shopt -u nullglob

        ) ||
            die "Failed to create secure_image.zip."

    else

        log_warn "secure_image directory not found."

    fi


    # --------------------------------------------------------
    # Copy ZIP files
    # --------------------------------------------------------

    log_info "Copying ZIP artifacts..."

    shopt -s nullglob

    ZIP_FILES=(
        "$GENERATED_ARTIFACT_DIR"/*.zip
    )


    if [[ ${#ZIP_FILES[@]} -gt 0 ]]; then

        cp -f \
            "${ZIP_FILES[@]}" \
            "$TARGET_OUT_DIR/" ||
            die "Failed to copy ZIP artifacts."

    else

        log_warn "No ZIP files found."

    fi

    shopt -u nullglob


    # --------------------------------------------------------
    # Copy firmware package
    # --------------------------------------------------------

    if [[ -f "$GENERATED_ARTIFACT_DIR/libre_firmware.libre" ]]; then

        log_info "Copying libre_firmware.libre..."

        cp -f \
            "$GENERATED_ARTIFACT_DIR/libre_firmware.libre" \
            "$TARGET_OUT_DIR/" ||
            die "Failed to copy libre_firmware.libre."

    else

        log_warn "libre_firmware.libre not found."

    fi
    
    # --------------------------------------------------------
    # Copy ameba-image-core-rtl8730elh-va7.rootfs-XXXXXXXXXXXXXXX.breakpad-symbols.tar.gz
    # --------------------------------------------------------


    # --------------------------------------------------------
    # Archive execution log
    # --------------------------------------------------------

    BREAKPADS_PATH="${SDK_DIR}/images/"

    BREAKPAD_FILE=$(find "$BREAKPADS_PATH" -maxdepth 1 -type f -name '*breakpad-symbols.tar.gz' -print -quit)

    if [[ -n "$BREAKPAD_FILE" ]]; then

       log_info "Copying breakpad symbols archive..."

        cp -f \
            "$BREAKPAD_FILE" \
            "$TARGET_OUT_DIR/" ||
            die "Failed to copy breakpad symbols archive."

    else

        log_warn "Breakpad symbols archive not found in:"
        log_warn "$BREAKPADS_PATH"

    fi

    

    # --------------------------------------------------------
    # Copy fwVersion.conf
    # --------------------------------------------------------

    if [[ -f "$FWVERSION_PATH" ]]; then

        log_info "Copying fwVersion.conf..."

        cp -f \
            "$FWVERSION_PATH" \
            "$TARGET_OUT_DIR/" ||
            die "Failed to copy fwVersion.conf."

    else

        log_warn "fwVersion.conf not found:"
        log_warn "$FWVERSION_PATH"

    fi


    log_info "Artifacts successfully copied."

fi


# ============================================================
# REMOTE SERVER CONFIGURATION
# ============================================================

REMOTE_SERVER="172.16.2.198"

REMOTE_USER="librebuild"

REMOTE_TARGET_DIR="/media/librebuildls10/Volume13/LSBuilds_QA/ManualBuilds/LS4_Builds/"


# ============================================================
# BUILD LINK
# ============================================================

BUILD_LINK="http://172.16.2.60/ManualBuilds/LS4_Builds/${OUTDIR_NAME}"


# ============================================================
# SCP OPTION
#
# Your original script defined these variables but did not
# actually perform SCP.
#
# Keep false if TARGET_OUT_DIR is already on the shared mount.
# Change to true only if you really need SCP.
# ============================================================

ENABLE_SCP="false"


if [[ "$ENABLE_SCP" == "true" ]]; then

    log_info "=========================================="
    log_info "COPYING OUTPUT TO REMOTE SERVER"
    log_info "=========================================="


    if ! command -v scp >/dev/null 2>&1; then

        die "scp command not found."

    fi


    log_info "Remote server : ${REMOTE_SERVER}"
    log_info "Remote user   : ${REMOTE_USER}"
    log_info "Remote path   : ${REMOTE_TARGET_DIR}"


    scp -r \
        "$TARGET_OUT_DIR" \
        "${REMOTE_USER}@${REMOTE_SERVER}:${REMOTE_TARGET_DIR}" ||
        die "SCP to remote server failed."


    log_info "SCP completed successfully."

fi


# ============================================================
# SUCCESS EMAIL
# ============================================================

BODY="LS4 Firmware Artifacts Location:\n\nBuild Download Link:\n${BUILD_LINK}"


if [[ -f "$SCRIPT_PATH/sendemail_auto.py" ]]; then

    log_info "Sending success notification email..."


    ATTACHMENT_PATH=""


    if [[ -f "${TARGET_OUT_DIR}/${VERSION_NUMBER}_execution_logs.zip" ]]; then

        ATTACHMENT_PATH="${TARGET_OUT_DIR}/${VERSION_NUMBER}_execution_logs.zip"

    fi


    python3 "$SCRIPT_PATH/sendemail_auto.py" \
        "LS4_Build" \
        "Successful" \
        "$ATTACHMENT_PATH" \
        "$BODY" \
        "$APP_SVN_VERSION" \
        "$VERSION_NUMBER" \
        "$BUILD_TRIGGERED_BY" \
        "$MACHINE" \
        "$DISTRO" \
        "$BUILD_TARGET" \
        "$NORMAL_DTB" \
        "$RECOVERY_DTB" \
        "$BUILD_LINK" || true

else

    log_warn "sendemail_auto.py not found:"
    log_warn "$SCRIPT_PATH/sendemail_auto.py"

fi


# ============================================================
# SUCCESS
# ============================================================

log_info "=========================================="
log_info " LS4 BUILD COMPLETED SUCCESSFULLY"
log_info "=========================================="

log_info "Build Link : ${BUILD_LINK}"
log_info "Output     : ${TARGET_OUT_DIR}"
log_info "SVN Rev    : ${APP_SVN_VERSION}"
log_info "Version    : ${VERSION_NUMBER}"

log_info "=========================================="

exit 0

