#!/usr/bin/env bash
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"
set -euo pipefail

# ==============================================================================
# CONFIGURATION (Customize your details & URLs here)
# ==============================================================================
# 1. libdragon & tiny3d Configuration
LIBDRAGON_REPO_URL="https://github.com/n64brew/libdragon.git"
LIBDRAGON_BRANCH="preview"
LIBDRAGON_DIR="libdragon"

TINY3D_REPO_URL="https://github.com/HailToDodongo/tiny3d.git"
TINY3D_BRANCH="main"
TINY3D_DIR="tiny3d"

INSTALL_PREFIX="/opt/libdragon"

# 2. OpenLara64 & Game Data Configuration
OPENLARA_REPO_URL="https://github.com/daevangelion/OpenLara64.git"
OPENLARA_DIR="OpenLara64"

# Download URL to your .tar.gz archive (must contain the "gamedata" folder)
# Example: GAMEDATA_TAR_URL="https://your-download-url.xyz/gamedata.tar.gz"
GAMEDATA_TAR_URL=""
# ==============================================================================

REBUILD_TOOLCHAIN=false
WITH_TINY3D=true
BUILD_UB="auto"

for arg in "$@"; do
    case "$arg" in
        --rebuild-toolchain) REBUILD_TOOLCHAIN=true ;;
        --no-tiny3d) WITH_TINY3D=false ;;
        --ub) BUILD_UB=true ;;
        --no-ub) BUILD_UB=false ;;
        -h|--help)
            echo "Usage: ./build_openlara64_all_in_one.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --rebuild-toolchain   Forces a complete rebuild of the MIPS64 toolchain"
            echo "  --no-tiny3d           Skips cloning/compiling tiny3d"
            echo "  --ub                  Forces the build of Unfinished Business"
            echo "  --no-ub               Skips Unfinished Business (even if data is present)"
            echo "  -h, --help            Shows this help message"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg (use --help for help)"
            exit 1
            ;;
    esac
done

if [[ "${MSYSTEM:-}" != "UCRT64" ]]; then
    echo "ERROR: Please run this script inside the 'MSYS2 UCRT64' shell!"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$SCRIPT_DIR" == *" "* ]]; then
    echo "ERROR: The path '$SCRIPT_DIR' contains spaces!"
    echo "Please rename the folder (e.g., to 'TombRaider64') and run it again."
    exit 1
fi

JOBS="$(nproc)"

sync_repo() {
    local repo_url="$1" branch="$2" target_dir="$3" name="$4"
    if [[ ! -d "$target_dir" ]]; then
        echo "Folder '$name' not found. Cloning repository ($branch)..."
        git clone -b "$branch" "$repo_url" "$target_dir"
    else
        echo "Folder '$name' found. Checking for updates..."
        if [[ ! -d "$target_dir/.git" ]]; then
            echo "ERROR: '$target_dir' exists, but is not a Git repository!"
            exit 1
        fi
        git -C "$target_dir" fetch origin "$branch"
        local local_hash remote_hash
        local_hash=$(git -C "$target_dir" rev-parse HEAD)
        remote_hash=$(git -C "$target_dir" rev-parse "origin/$branch")
        if [[ "$local_hash" != "$remote_hash" ]]; then
            echo "New version found for '$name'! Updating..."
            git -C "$target_dir" reset --hard HEAD
            git -C "$target_dir" pull origin "$branch"
            git -C "$target_dir" submodule update --init --recursive
        else
            echo "'$name' is already up to date ($local_hash)."
        fi
    fi
}

echo "=== [1/7] Checking, installing, and updating UCRT64 packages ==="
PACKAGES=(
    base-devel
    git
    texinfo
    mingw-w64-ucrt-x86_64-curl
    mingw-w64-ucrt-x86_64-unzip
    mingw-w64-ucrt-x86_64-python
    util-linux
    mingw-w64-ucrt-x86_64-gcc
    mingw-w64-ucrt-x86_64-make
    mingw-w64-ucrt-x86_64-cmake
    mingw-w64-ucrt-x86_64-gmp
    mingw-w64-ucrt-x86_64-mpfr
    mingw-w64-ucrt-x86_64-mpc
    mingw-w64-ucrt-x86_64-isl
    mingw-w64-ucrt-x86_64-zlib
    mingw-w64-ucrt-x86_64-zstd
    mingw-w64-ucrt-x86_64-ffmpeg
)
pacman -Sy --needed --noconfirm "${PACKAGES[@]}" || true

echo "=== [2/7] Configuring environment variables (N64_INST) ==="
export N64_INST="$INSTALL_PREFIX"
export PATH="$N64_INST/bin:$PATH"
if ! grep -q "export N64_INST=" ~/.bashrc 2>/dev/null; then
    echo "export N64_INST=\"$INSTALL_PREFIX\"" >> ~/.bashrc
    echo 'export PATH="$N64_INST/bin:$PATH"' >> ~/.bashrc
    echo "N64_INST has been permanently added to ~/.bashrc."
fi

echo "=== [3/7] Checking, building & installing libdragon ==="
LIBDRAGON_PATH="$SCRIPT_DIR/$LIBDRAGON_DIR"
sync_repo "$LIBDRAGON_REPO_URL" "$LIBDRAGON_BRANCH" "$LIBDRAGON_PATH" "$LIBDRAGON_DIR"
cd "$LIBDRAGON_PATH"

if [[ "$REBUILD_TOOLCHAIN" == true || ! -f "$N64_INST/bin/mips64-elf-gcc.exe" ]]; then
    if [[ "$REBUILD_TOOLCHAIN" == true ]]; then
        echo "--rebuild-toolchain active: Rebuilding MIPS64 toolchain from scratch..."
    else
        echo "MIPS64 toolchain not found. Starting initial build (approx. 15-30 mins)..."
    fi

    if [[ -f "./tools/build-toolchain.sh" ]]; then
        git checkout -- ./tools/build-toolchain.sh 2>/dev/null || true
        sed -i 's/^GMP_V=.*/GMP_V=""/; s/^MPC_V=.*/MPC_V=""/; s/^MPFR_V=.*/MPFR_V=""/' ./tools/build-toolchain.sh
        rm -rf ./toolchain/gcc-*/gmp ./toolchain/gcc-*/mpfr ./toolchain/gcc-*/mpc 2>/dev/null || true

        chmod +x ./tools/build-toolchain.sh
        ./tools/build-toolchain.sh
    else
        echo "ERROR: './tools/build-toolchain.sh' not found!"
        exit 1
    fi
else
    echo "MIPS64 toolchain already installed (use --rebuild-toolchain to force a rebuild)."
fi

if [[ -f "./tools/n64sym/n64sym.cpp" ]]; then
    git checkout -- ./tools/n64sym/n64sym.cpp 2>/dev/null || true
    if grep -q "assert(!a.frames.empty());" "./tools/n64sym/n64sym.cpp"; then
        echo "Applying GCC-16 compatibility patch for n64sym.cpp..."
        sed -i 's/assert(!a.frames.empty());/if (a.frames.empty()) break;/g' ./tools/n64sym/n64sym.cpp
    fi
fi

echo "Compiling and installing libdragon & host tools..."
make -j"$JOBS"
make install
make -C tools -j"$JOBS"
make -C tools install

if [[ "$WITH_TINY3D" == true ]]; then
    echo "=== [4/7] Checking, building & installing tiny3d ==="
    TINY3D_PATH="$SCRIPT_DIR/$TINY3D_DIR"
    sync_repo "$TINY3D_REPO_URL" "$TINY3D_BRANCH" "$TINY3D_PATH" "$TINY3D_DIR"
    cd "$TINY3D_PATH"
    echo "Compiling and installing tiny3d & gltf_importer..."
    make -j"$JOBS"
    make install
    make -C tools/gltf_importer -j"$JOBS"
    make -C tools/gltf_importer install || install -Cv -m 0755 tools/gltf_importer/gltf_to_t3d.exe "$N64_INST/bin/"
else
    echo "=== [4/7] Skipping tiny3d (--no-tiny3d) ==="
fi

echo "=== [5/7] Checking, cloning, or updating OpenLara64 repository ==="
PROJECT_DIR="$SCRIPT_DIR/$OPENLARA_DIR"

if [[ ! -d "$PROJECT_DIR" ]]; then
    echo "Folder '$OPENLARA_DIR' not found. Cloning repository..."
    git clone "$OPENLARA_REPO_URL" "$PROJECT_DIR"
else
    echo "Folder '$OPENLARA_DIR' found. Checking for updates..."
    if [[ ! -d "$PROJECT_DIR/.git" ]]; then
        echo "ERROR: '$PROJECT_DIR' exists, but is not a Git repository!"
        exit 1
    fi
    git -C "$PROJECT_DIR" fetch origin
    LOCAL_HASH=$(git -C "$PROJECT_DIR" rev-parse HEAD)
    REMOTE_HASH=$(git -C "$PROJECT_DIR" rev-parse @{u} 2>/dev/null || echo "$LOCAL_HASH")
    if [[ "$LOCAL_HASH" != "$REMOTE_HASH" ]]; then
        echo "New version found for OpenLara64! Updating..."
        git -C "$PROJECT_DIR" checkout -- tools/n64_magma/strip_phd.c 2>/dev/null || true
        git -C "$PROJECT_DIR" pull --ff-only
    else
        echo "OpenLara64 is already up to date ($LOCAL_HASH)."
    fi
fi

echo "=== [6/7] Checking, downloading, or manually providing game data ==="
GAMEDATA_DIR="$PROJECT_DIR/gamedata"

if [[ ! -d "$GAMEDATA_DIR" ]]; then
    if [[ -n "${GAMEDATA_TAR_URL:-}" && "$GAMEDATA_TAR_URL" != *"your-download-url"* ]]; then
        ARCHIVE_TMP="$SCRIPT_DIR/gamedata_download.tar.gz"
        echo "Downloading game data from: $GAMEDATA_TAR_URL"
        curl -fL --progress-bar "$GAMEDATA_TAR_URL" -o "$ARCHIVE_TMP"
        echo "Extracting archive to $PROJECT_DIR..."
        tar -xzf "$ARCHIVE_TMP" -C "$PROJECT_DIR"
        rm -f "$ARCHIVE_TMP"

        if [[ ! -d "$GAMEDATA_DIR" ]]; then
            echo "ERROR: No '$GAMEDATA_DIR' folder found after extraction!" >&2
            exit 1
        fi
    else
        mkdir -p "$GAMEDATA_DIR"
        echo ""
        echo "=================================================================="
        echo " MANUAL GAME DATA REQUIRED"
        echo "=================================================================="
        echo " No download URL is configured for the game data."
        echo " The target folder has already been created for you:"
        echo ""
        echo "   $GAMEDATA_DIR"
        echo ""
        echo " Please copy your Tomb Raider 1 game data (e.g. the"
        echo " DATA, FMV folders and the MP3 tracks) into this directory now."
        echo "=================================================================="
        while true; do
            read -rp " Press [ENTER] once the files have been copied... "
            if [[ -n "$(ls -A "$GAMEDATA_DIR" 2>/dev/null)" ]]; then
                echo "Game data found! Continuing with the build..."
                break
            else
                echo "NOTICE: The folder '$GAMEDATA_DIR' is still empty!"
                echo "Please copy the files into it first and press [ENTER] again."
            fi
        done
    fi
else
    echo "Folder '$GAMEDATA_DIR' already exists – skipping download/prompt."
fi

# Ensure directory structure for OpenLara64 (TOMBENG/DATA & TOMBENG/FMV)
if [[ -d "$GAMEDATA_DIR/DATA" && ! -d "$GAMEDATA_DIR/TOMBENG/DATA" ]]; then
    mkdir -p "$GAMEDATA_DIR/TOMBENG"
    mv "$GAMEDATA_DIR/DATA" "$GAMEDATA_DIR/TOMBENG/"
    [[ -d "$GAMEDATA_DIR/FMV" ]] && mv "$GAMEDATA_DIR/FMV" "$GAMEDATA_DIR/TOMBENG/"
fi

# Convert filenames in TOMBENG/DATA to lowercase (important for GNU Make)
DATA_PATH="$GAMEDATA_DIR/TOMBENG/DATA"
if [[ -d "$DATA_PATH" ]]; then
    cd "$DATA_PATH"
    for f in *; do
        lower=$(printf '%s' "$f" | tr '[:upper:]' '[:lower:]')
        if [[ "$f" != "$lower" ]]; then
            mv "$f" "$f.tmp" && mv "$f.tmp" "$lower"
        fi
    done
fi

# Automatic check for Unfinished Business add-on files
HAS_UB_FILES=false
if [[ -f "$DATA_PATH/egypt.phd" && -f "$DATA_PATH/cat.phd" && -f "$DATA_PATH/end.phd" && -f "$DATA_PATH/end2.phd" ]]; then
    HAS_UB_FILES=true
fi

if [[ "$BUILD_UB" == "auto" ]]; then
    if [[ "$HAS_UB_FILES" == true ]]; then
        echo "Unfinished Business game data detected – enabling add-on build automatically."
        BUILD_UB=true
    else
        echo "No Unfinished Business game data found – skipping add-on build."
        BUILD_UB=false
    fi
elif [[ "$BUILD_UB" == true && "$HAS_UB_FILES" == false ]]; then
    echo "WARNING: --ub was specified, but add-on files (egypt.phd, cat.phd, end.phd, end2.phd) are missing."
    echo "Skipping Unfinished Business build to prevent errors."
    BUILD_UB=false
fi

echo "=== [7/7] Compiling OpenLara64 ROM ==="
cd "$PROJECT_DIR"

# Workaround for GCC -Werror warning in strip_phd.c
if [[ -f "tools/n64_magma/strip_phd.c" ]] && ! grep -q "(void)kept_tile_bytes;" "tools/n64_magma/strip_phd.c"; then
    sed -i 's/size_t kept_tile_bytes = 0;/size_t kept_tile_bytes = 0;\n    (void)kept_tile_bytes;/' tools/n64_magma/strip_phd.c
fi

N64_DIR="$PROJECT_DIR/n64_magma"
cd "$N64_DIR"
export ASSET_ROOT="$DATA_PATH"

if [[ -f "$N64_INST/bin/n64sym.exe" ]]; then
    mv -f "$N64_INST/bin/n64sym.exe" "$N64_INST/bin/n64sym.exe.disabled"
fi
cat << 'EOF' > "$N64_INST/bin/n64sym"
#!/bin/sh
for last; do true; done
: > "$last"
EOF
chmod +x "$N64_INST/bin/n64sym"

echo "Compiling main game (openlara-n64.z64)..."
./docker-entrypoint.sh -j"$JOBS"
if [[ ! -f "$N64_DIR/openlara-n64.z64" ]]; then
    ./docker-entrypoint.sh -j1
fi

if [[ "$BUILD_UB" == true ]]; then
    echo "Compiling Unfinished Business (openlara-ub-n64.z64)..."
    ./docker-entrypoint.sh UB=1 N64SYM=true -j"$JOBS"
    if [[ ! -f "$N64_DIR/openlara-ub-n64.z64" ]]; then
        ./docker-entrypoint.sh UB=1 N64SYM=true -j1
    fi
fi

echo "=================================================================="
echo " DONE! Your ROM(s) are located at:"
echo " - $N64_DIR/openlara-n64.z64"
[[ "$BUILD_UB" == true ]] && echo " - $N64_DIR/openlara-ub-n64.z64"
echo "=================================================================="
