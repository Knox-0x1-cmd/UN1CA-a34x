#!/usr/bin/env bash
# Copyright (c) 2025 Salvo Giangreco
# SPDX-License-Identifier: GPL-3.0-or-later

# [
source "$SRC_DIR/scripts/utils/firmware_utils.sh" || exit 1

FORCE=false

FIRMWARES=()
MODEL=""
CSC=""
IMEI=""
SERIAL_NO=""
LATEST_FIRMWARE=""
ZIP_FILE=""

PREPARE_SCRIPT()
{
    local EXTRA_FIRMWARES=()
    local IGNORE_SOURCE=false
    local IGNORE_TARGET=false

    while [ "$#" != 0 ]; do
        if [[ "$1" == "--force" ]] || [[ "$1" == "-f" ]]; then
            FORCE=true
        elif [[ "$1" == "--ignore-source" ]]; then
            IGNORE_SOURCE=true
        elif [[ "$1" == "--ignore-target" ]]; then
            IGNORE_TARGET=true
        elif [[ "$1" == "-"* ]]; then
            LOGE "Unknown option: $1"
            PRINT_USAGE
            exit 1
        else
            EXTRA_FIRMWARES+=("$1")
        fi

        shift
    done

    if ! $IGNORE_SOURCE; then
        _CHECK_NON_EMPTY_PARAM "SOURCE_FIRMWARE" "$SOURCE_FIRMWARE" || exit 1
        FIRMWARES+=("$SOURCE_FIRMWARE")
        IFS=':' read -r -a SOURCE_EXTRA_FIRMWARES <<< "$SOURCE_EXTRA_FIRMWARES"
        if [ "${#SOURCE_EXTRA_FIRMWARES[@]}" -ge 1 ]; then
            FIRMWARES+=("${SOURCE_EXTRA_FIRMWARES[@]}")
        fi
    fi

    if ! $IGNORE_TARGET; then
        _CHECK_NON_EMPTY_PARAM "TARGET_FIRMWARE" "$TARGET_FIRMWARE" || exit 1
        FIRMWARES+=("$TARGET_FIRMWARE")
        IFS=':' read -r -a TARGET_EXTRA_FIRMWARES <<< "$TARGET_EXTRA_FIRMWARES"
        if [ "${#TARGET_EXTRA_FIRMWARES[@]}" -ge 1 ]; then
            FIRMWARES+=("${TARGET_EXTRA_FIRMWARES[@]}")
        fi
    fi

    if [ "${#EXTRA_FIRMWARES[@]}" -ge 1 ]; then
        FIRMWARES+=("${EXTRA_FIRMWARES[@]}")
    fi
}

PRINT_USAGE()
{
    echo "Usage: download_fw [options] <firmware>" >&2
    echo " --ignore-source : Skip parsing source firmware flags" >&2
    echo " --ignore-target : Skip parsing target firmware flags" >&2
    echo " -f, --force : Force firmware download" >&2
}

RESOLVE_FW_URL()
{
    local REQ_MODEL="$1"
    local SOURCE_MODEL
    local TARGET_MODEL
    local ENTRY

    SOURCE_MODEL="$(cut -d "/" -f 1 -s <<< "${SOURCE_FIRMWARE:-}")"
    TARGET_MODEL="$(cut -d "/" -f 1 -s <<< "${TARGET_FIRMWARE:-}")"

    if [ -n "${EXTRA_FW_URLS:-}" ]; then
        IFS='|' read -r -a EXTRA_MAP <<< "$EXTRA_FW_URLS"
        for ENTRY in "${EXTRA_MAP[@]}"; do
            if [[ "${ENTRY%%=*}" == "$REQ_MODEL" ]] && [ -n "${ENTRY#*=}" ]; then
                echo "${ENTRY#*=}"
                return 0
            fi
        done
    fi

    if [[ "$REQ_MODEL" == "$SOURCE_MODEL" ]] && [ -n "${SOURCE_FW_URL:-}" ]; then
        echo "$SOURCE_FW_URL"
        return 0
    fi

    if [[ "$REQ_MODEL" == "$TARGET_MODEL" ]] && [ -n "${TARGET_FW_URL:-}" ]; then
        echo "$TARGET_FW_URL"
        return 0
    fi

    return 1
}

VERIFY_ODIN_PACKAGES()
{
    local FILE_NAME
    local LENGTH
    local STORED_HASH
    local CALCULATED_HASH

    while IFS= read -r f; do
        FILE_NAME="$(basename "$f")"
        LOG_STEP_IN "- Verifying $FILE_NAME..."

        FILE_NAME="${FILE_NAME%.md5}"

        # Samsung stores the output of `md5sum` at the very end of the file
        LENGTH="32" # Length of MD5 hash
        LENGTH="$((LENGTH + 2))" # 2 whitespace chars
        LENGTH="$((LENGTH + ${#FILE_NAME}))" # File name without .md5 extension
        LENGTH="$((LENGTH + 1))" # 1 newline char

        STORED_HASH="$(tail -c "$LENGTH" "$f" | cut -d " " -f 1 -s)"
        if [ ! "$STORED_HASH" ] || [[ "${#STORED_HASH}" != "32" ]]; then
            LOG "\033[0;31m! Expected hash could not be parsed\033[0m"
            exit 1
        fi

        CALCULATED_HASH="$(head -c-$LENGTH "$f" | md5sum | cut -d " " -f 1 -s)"

        if [[ "$STORED_HASH" != "$CALCULATED_HASH" ]]; then
            LOG "\033[0;31m! File is damaged\033[0m"
            exit 1
        fi

        LOG_STEP_OUT
    done < <(find "$ODIN_DIR/${MODEL}_${CSC}" -type f -name "*.md5")
}

DETECT_ACTUAL_FIRMWARE()
{
    local AP_FILE
    local CSC_FILE
    local CP_FILE
    local ACTUAL_PDA=""
    local ACTUAL_CSC=""
    local ACTUAL_CP=""
    local CSC_BASE=""

    AP_FILE="$(find "$ODIN_DIR/${MODEL}_${CSC}" -maxdepth 1 -name "AP_*.tar.md5" | sort -r | head -n 1)"
    CSC_FILE="$(find "$ODIN_DIR/${MODEL}_${CSC}" -maxdepth 1 \( -name "CSC_*.tar.md5" -o -name "HOME_CSC_*.tar.md5" \) | sort -r | head -n 1)"
    CP_FILE="$(find "$ODIN_DIR/${MODEL}_${CSC}" -maxdepth 1 -name "CP_*.tar.md5" | sort -r | head -n 1)"

    if [ -n "$AP_FILE" ]; then
        ACTUAL_PDA="$(basename "$AP_FILE" | cut -d '_' -f 2 -s)"
    fi

    if [ -n "$CSC_FILE" ]; then
        CSC_BASE="$(basename "$CSC_FILE")"
        if [[ "$CSC_BASE" == HOME_CSC_* ]]; then
            ACTUAL_CSC="$(cut -d '_' -f 4 -s <<< "$CSC_BASE")"
        else
            ACTUAL_CSC="$(cut -d '_' -f 3 -s <<< "$CSC_BASE")"
        fi
    fi

    if [ -n "$CP_FILE" ]; then
        ACTUAL_CP="$(basename "$CP_FILE" | cut -d '_' -f 2 -s)"
    else
        ACTUAL_CP="$ACTUAL_PDA"
    fi

    if [ -n "$ACTUAL_PDA" ]; then
        [ -z "$ACTUAL_CSC" ] && ACTUAL_CSC="$CSC"
        [ -z "$ACTUAL_CP" ] && ACTUAL_CP="$ACTUAL_PDA"
        echo "${ACTUAL_PDA}/${ACTUAL_CSC}/${ACTUAL_CP}"
        return 0
    fi

    return 1
}
# ]

PREPARE_SCRIPT "$@"

for i in "${FIRMWARES[@]}"; do
    PARSE_FIRMWARE_STRING "$i" || exit 1

    FW_URL="$(RESOLVE_FW_URL "$MODEL" || true)"
    LATEST_FIRMWARE="$(GET_LATEST_FIRMWARE "$MODEL" "$CSC" 2> /dev/null || true)"

    LOG_STEP_IN "- Processing $MODEL firmware with $CSC CSC"
    LOG "- Downloaded firmware: $(cat "$ODIN_DIR/${MODEL}_${CSC}/.downloaded" 2> /dev/null)"
    LOG "- Extracted firmware: $(cat "$FW_DIR/${MODEL}_${CSC}/.extracted" 2> /dev/null)"
    [ -n "$LATEST_FIRMWARE" ] && LOG "- Latest available firmware (FUS): $LATEST_FIRMWARE"

    LOG_STEP_IN

    if ! $FORCE; then
        URL_CHANGED=false
        if [ -n "$FW_URL" ] && [ -f "$ODIN_DIR/${MODEL}_${CSC}/.url" ]; then
            if [[ "$(cat "$ODIN_DIR/${MODEL}_${CSC}/.url")" != "$FW_URL" ]]; then
                URL_CHANGED=true
            fi
        fi

        if ! $URL_CHANGED; then
            if [ -f "$FW_DIR/${MODEL}_${CSC}/.extracted" ]; then
                LOG "\033[0;33m! This firmware has already been extracted, skipping\033[0m"
                LOG_STEP_OUT; LOG_STEP_OUT
                continue
            fi

            if [ -f "$ODIN_DIR/${MODEL}_${CSC}/.downloaded" ]; then
                LOG "\033[0;33m! This firmware has already been downloaded, skipping\033[0m"
                LOG_STEP_OUT; LOG_STEP_OUT
                continue
            fi
        fi
    fi

    if [ -z "$FW_URL" ]; then
        LOGE "No direct firmware URL provided for $MODEL ($i). Set SOURCE_FW_URL / TARGET_FW_URL / EXTRA_FW_URLS."
        exit 1
    fi

    LOG "- Downloading firmware from direct URL..."
    [ -d "$ODIN_DIR/${MODEL}_${CSC}" ] && rm -rf "$ODIN_DIR/${MODEL}_${CSC}"
    mkdir -p "$ODIN_DIR/${MODEL}_${CSC}"

    if ! wget --content-disposition --progress=bar:force:noscroll -P "$ODIN_DIR/${MODEL}_${CSC}" "$FW_URL"; then
        rm -rf "$ODIN_DIR/${MODEL}_${CSC}"
        LOGE "Failed to download firmware for $MODEL ($CSC)"
        exit 1
    fi

    ZIP_FILE="$(find "$ODIN_DIR/${MODEL}_${CSC}" -maxdepth 1 -type f -name "*.zip" | sort -r | head -n 1)"
    if [ -n "$ZIP_FILE" ] && [ -f "$ZIP_FILE" ]; then
        LOG "- Extracting $(basename "$ZIP_FILE")..."
        EVAL "unzip -o \"$ZIP_FILE\" -d \"$ODIN_DIR/${MODEL}_${CSC}\" && rm -f \"$ZIP_FILE\"" || exit 1
    fi

    if ! find "$ODIN_DIR/${MODEL}_${CSC}" -maxdepth 1 -type f -name "*.md5" | grep -q .; then
        rm -rf "$ODIN_DIR/${MODEL}_${CSC}"
        LOGE "No Odin .tar.md5 packages found after downloading $MODEL ($CSC)"
        exit 1
    fi

    VERIFY_ODIN_PACKAGES

    ACTUAL_FIRMWARE="$(DETECT_ACTUAL_FIRMWARE || true)"
    if [ -n "$ACTUAL_FIRMWARE" ]; then
        echo -n "$ACTUAL_FIRMWARE" > "$ODIN_DIR/${MODEL}_${CSC}/.downloaded"
        LOG "- Actual downloaded firmware: $ACTUAL_FIRMWARE"
    elif [ -n "$LATEST_FIRMWARE" ]; then
        echo -n "$LATEST_FIRMWARE" > "$ODIN_DIR/${MODEL}_${CSC}/.downloaded"
    else
        LOGE "Could not determine firmware build version from Odin packages"
        exit 1
    fi

    echo -n "$FW_URL" > "$ODIN_DIR/${MODEL}_${CSC}/.url"

    LOG_STEP_OUT; LOG_STEP_OUT
done

exit 0
