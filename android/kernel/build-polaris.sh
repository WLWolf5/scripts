#!/bin/bash

# Some logics of this script are copied from [scripts/build_kernel]. Thanks to UtsavBalar1231.

# Ensure the script exits on error
set -e

TOOLCHAIN_PATH=$PWD/toolchain
TOOLCHAIN_CLANG_PATH=$TOOLCHAIN_PATH/clang-r536225/bin
TOOLCHAIN_ARM64_PATH=$TOOLCHAIN_PATH/arm-gnu-toolchain-15.3.rel2-x86_64-aarch64-none-linux-gnu/bin
TOOLCHAIN_ARM_PATH=$TOOLCHAIN_PATH/arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-linux-gnueabihf/bin
GIT_COMMIT_ID=$(git rev-parse --short=8 HEAD)
TARGET_DEVICE=$1

if [ -z "$1" ]; then
    echo "Error: No argument provided, please specific a target device." 
    echo "If you need KernelSU, please add [ksu] as the second arg."
    echo "Examples:"
    echo "Build for lmi(K30 Pro/POCO F2 Pro) without KernelSU:"
    echo "    bash build.sh lmi"
    echo "Build for umi(Mi10) with KernelSU:"
    echo "    bash build.sh umi ksu"
    exit 1
fi



if [ ! -d $TOOLCHAIN_PATH ]; then
    echo "TOOLCHAIN_PATH [$TOOLCHAIN_PATH] does not exist."
    echo "Please ensure the toolchain is there, or change TOOLCHAIN_PATH in the script to your toolchain path."
    exit 1
fi

echo "TOOLCHAIN_PATH: [$TOOLCHAIN_PATH]"
export PATH="$TOOLCHAIN_CLANG_PATH:$TOOLCHAIN_ARM64_PATH:$TOOLCHAIN_ARM_PATH:$PATH"

if ! command -v aarch64-none-linux-gnu-ld >/dev/null 2>&1; then
    echo "[aarch64-none-linux-gnu-ld] does not exist, please check your environment."
    exit 1
fi

if ! command -v arm-none-linux-gnueabihf-ld >/dev/null 2>&1; then
    echo "[arm-none-linux-gnueabihf-ld] does not exist, please check your environment."
    exit 1
fi

if ! command -v clang >/dev/null 2>&1; then
    echo "[clang] does not exist, please check your environment."
    exit 1
fi


# Enable ccache for speed up compiling 
export CCACHE_DIR="$PWD/.cache/ccache_mikernel" 
export CC="ccache gcc"
export CXX="ccache g++"
export PATH="/usr/lib/ccache:$PATH"
echo "CCACHE_DIR: [$CCACHE_DIR]"


MAKE_ARGS="ARCH=arm64 SUBARCH=arm64 O=out CC=clang CROSS_COMPILE=aarch64-none-linux-gnu- CROSS_COMPILE_ARM32=arm-none-linux-gnueabihf- CROSS_COMPILE_COMPAT=arm-none-linux-gnueabihf- CLANG_TRIPLE=aarch64-none-linux-gnu-"


if [ "$1" == "j1" ]; then
    make $MAKE_ARGS -j1
    exit
fi

if [ "$1" == "continue" ]; then
    make $MAKE_ARGS -j$(nproc)
    exit
fi

if [ ! -f "arch/arm64/configs/${TARGET_DEVICE}_defconfig" ]; then
    echo "No target device [${TARGET_DEVICE}] found."
    echo "Avaliable defconfigs, please choose one target from below down:"
    ls arch/arm64/configs/*_defconfig
    exit 1
fi


# Check clang is existing.
echo "[clang --version]:"
clang --version

# Add date to local version
local_version_str="-perf"
local_version_date_str="-$(date +%Y%m%d)-${GIT_COMMIT_ID}-perf"

sed -i "s/${local_version_str}/${local_version_date_str}/g" arch/arm64/configs/${TARGET_DEVICE}_defconfig

make $MAKE_ARGS ${TARGET_DEVICE}_defconfig

make $MAKE_ARGS -j$(nproc)

if [ -f "out/arch/arm64/boot/Image" ]; then
    echo "The file [out/arch/arm64/boot/Image] exists. AOSP Build successfully."
else
    echo "The file [out/arch/arm64/boot/Image] does not exist. Seems AOSP build failed."
    exit 1
fi

echo "Generating [out/arch/arm64/boot/dtb]"
find out/arch/arm64/boot/dts -name '*.dtb' -exec cat {} + >out/arch/arm64/boot/dtb

echo "Build LineageOS Kernel Successed"

# Restore local version string
sed -i "s/${local_version_date_str}/${local_version_str}/g" arch/arm64/configs/${TARGET_DEVICE}_defconfig

# Packup kernel image
echo "Packing up kernel image"

git clone https://github.com/liyafe1997/AnyKernel3 -b kona --single-branch --depth=1 anykernel
cd anykernel
mkdir kernels
cp ../out/arch/arm64/boot/Image kernels

# Enable flash dtb
cp ../out/arch/arm64/boot/dtb kernels
sed -i 's/# mv/mv/g' anykernel.sh

ZIP_FILENAME=Kernel_AOSP_${TARGET_DEVICE}_$(date +'%Y%m%d_%H%M%S')_anykernel3_${GIT_COMMIT_ID}.zip

zip -r9 $ZIP_FILENAME ./* -x .git .gitignore out/ ./*.zip
mkdir ../output
mv $ZIP_FILENAME ../output

echo "Pack up kernel image successed"