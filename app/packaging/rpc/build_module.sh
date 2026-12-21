#!/bin/bash
# Builds llama.cpp's RPC module for the app, and a worker to test it with
# (issue #35). They come from the llama.cpp version of llamadart, because the
# module and the library that loads it must match.
#
#   packaging/rpc/build_module.sh macos     # module, its base library, worker
#   packaging/rpc/build_module.sh android   # module for arm64; needs ANDROID_NDK
#
# The results go to build/rpc/<system>. lib/rpc.dart loads the module.
set -euo pipefail
cd "$(dirname "$0")/../.."
system=${1:?macos or android}
# llamadart 0.28 is built from llama.cpp v1.1.1, commit 1579b02.
tag=v1.1.1
commit=1579b0254527
source=build/rpc/llama.cpp-$tag
out=build/rpc/$system

if [[ ! -d $source ]]; then
  git clone --quiet --depth 1 --branch "$tag" https://github.com/ggml-org/llama.cpp.git "$source"
fi
[[ $(git -C "$source" rev-parse --short=12 HEAD) == "$commit" ]] ||
  { echo "Expected llama.cpp $commit in $source." >&2; exit 1; }

options=(-DGGML_BACKEND_DL=ON -DBUILD_SHARED_LIBS=ON -DGGML_RPC=ON -DGGML_OPENMP=OFF
  -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF
  -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_COMMON=OFF
  -DCMAKE_BUILD_TYPE=Release)
mkdir -p "$out"
case $system in
  macos)
    cmake -S "$source" -B "$source/build-macos" "${options[@]}" -DGGML_METAL=OFF -DGGML_BLAS=OFF >/dev/null
    cmake --build "$source/build-macos" --target ggml-rpc -j 4 >/dev/null
    cp "$source/build-macos/bin/libggml-rpc.so" "$source/build-macos/bin/libggml-base.1.dylib" "$out/"
    # llamadart's library holds its own copy of ggml-base; the module needs one too.
    install_name_tool -add_rpath @loader_path "$out/libggml-rpc.so" 2>/dev/null || true
    codesign -f -s - "$out/libggml-rpc.so" "$out/libggml-base.1.dylib" 2>/dev/null
    # A worker of the same version, with Metal, for trying it on this Mac.
    cmake -S "$source" -B "$source/build-worker" -DGGML_RPC=ON -DLLAMA_CURL=OFF \
      -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_SERVER=OFF \
      -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$source/build-worker" --target ggml-rpc-server -j 4 >/dev/null
    cp "$source/build-worker/bin/ggml-rpc-server" "$out/"
    ;;
  android)
    ndk=${ANDROID_NDK:?Set ANDROID_NDK to the Android NDK}
    # The module carries its own C++ library: llamadart's libggml-base.so does
    # not export it, and a module that expects it there cannot be loaded.
    cmake -S "$source" -B "$source/build-android" "${options[@]}" -DGGML_CPU=OFF \
      -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
      -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 -DANDROID_STL=c++_static \
      "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--exclude-libs,ALL" >/dev/null
    cmake --build "$source/build-android" --target ggml-rpc -j 4 >/dev/null
    # llamadart's Android bundle already has libggml-base.so of this version.
    "$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-strip -o "$out/libggml-rpc.so" \
      "$source/build-android/bin/libggml-rpc.so"
    ;;
  *) echo "macos or android" >&2; exit 2 ;;
esac
ls -l "$out"
