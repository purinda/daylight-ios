#!/bin/sh
# Builds Moonlight's streaming library, and what it needs, into
# GameStream/build/GameStreamCore.xcframework, for iPhone and iPad, their
# simulators, and this Mac, where the module's own tests run.
#
# The sources are the ones the Daylight Mac app pins, checked against the
# same checksums. An archive the Mac app has already downloaded into a
# checkout beside this one is used; any other is downloaded.
#
# Run it once before building the app, and again when it changes.
set -eu
cd "$(dirname "$0")"
out=$PWD/build
framework=$out/GameStreamCore.xcframework
if [ "$(uname -m)" != arm64 ]; then echo "This builds on a Mac with Apple silicon." >&2; exit 1; fi
stamp=$(shasum -a 256 prepare-core.sh | cut -d' ' -f1)
if [ -d "$framework" ] && [ "$(cat "$out/ready" 2>/dev/null)" = "$stamp" ]; then exit 0; fi

mkdir -p "$out/downloads"
if ! mkdir "$out/work" 2>/dev/null; then
    echo "Another build is using $out/work. If none is running, delete that folder." >&2
    exit 1
fi
log=$out/build.log
exec 3>&1
finish() {
    status=$?
    rm -rf "$out/work"
    if [ "$status" != 0 ]; then tail -30 "$log" >&3; echo "The build failed. All of it is in $log" >&3; fi
}
trap finish EXIT
rm -f "$out/ready"
echo "Building the streaming library (log at $log)"
exec > "$log" 2>&1

shared=$PWD/../../daylight/.build/daylight-deps/downloads
fetch() {
    repository=$1 revision=$2 checksum=$3 destination=$4
    archive=$shared/$revision.tar.gz
    if [ ! -f "$archive" ]; then
        archive=$out/downloads/$revision.tar.gz
        if [ ! -f "$archive" ]; then
            curl --fail --location --silent --show-error --retry 3 --proto '=https' --connect-timeout 20 \
                "https://codeload.github.com/$repository/tar.gz/$revision" -o "$archive.part"
            mv "$archive.part" "$archive"
        fi
    fi
    if [ "$(shasum -a 256 < "$archive" | cut -d' ' -f1)" != "$checksum" ]; then
        echo "Checksum mismatch for $archive"
        exit 1
    fi
    mkdir -p "$destination"
    tar -xzf "$archive" --strip-components 1 -C "$destination"
}

work=$out/work
cd "$work"
fetch moonlight-stream/moonlight-common-c bf0fe07b3df9b1250c9627bbebe18c30c7b5118b \
    1a306aa099a5bca740cb5425f86a13295a5b942f83689e8f4d6b086e8b1db17a core
fetch cgutman/enet dc2b340ad5014bdda041b331a118410569475e04 \
    17b1fef4fd1f0d391fc44a4b88bedcf029fb0278e0f98cb8223d13f5b6f31a85 core/enet
fetch sleepybishop/nanors 5438d0e7a3740edd3986b3d844a0988113bfa228 \
    401a2d9b4547608cf4bf627077ee954d05cc1dade593c1b673845413309e4a00 core/nanors
fetch libexpat/libexpat R_2_11_0 \
    4b85df712560046e50a272887c0d558ad0c58528dd49fd40cae3630993d4e813 libexpat
opus_version=1.6.1
fetch xiph/opus "v$opus_version" \
    bf0b97ec7a65890b8db90ef94c4d6c18de12584c3085031953a10986f5917745 opus
fetch openssl/openssl openssl-4.1.1 \
    70c2ff20924032ca78f1fb312dcc80f85e7c20c9c8f034a1b1be1a0fa65fb723 openssl

# What the app may call. Everything else is hidden inside the library, so
# that its copies of nanors and OpenSSL can't clash with the app's own.
cat > exports <<'LIST'
_Li*
_opus_multistream_decode
_opus_multistream_decoder_create
_opus_multistream_decoder_destroy
_opus_strerror
LIST

mkdir headers
cp core/src/Limelight.h opus/include/opus.h opus/include/opus_defines.h \
    opus/include/opus_multistream.h opus/include/opus_types.h headers/
cat > headers/module.modulemap <<'MAP'
module GameStreamCore {
    header "Limelight.h"
    header "opus_multistream.h"
    export *
}
MAP

jobs=$(sysctl -n hw.ncpu)
# build <name> <SDK> <CMake system> <OpenSSL target> <platform for the linker>
# <oldest version> <compiler's version flag>
build() (
    name=$1 sdk=$2 system=$3 crypto=$4 platform=$5 oldest=$6 flag=$7
    mkdir -p "$work/$name/openssl"
    cd "$work/$name"
    sysroot=$(xcrun --sdk "$sdk" --show-sdk-path)
    (
        cd openssl
        # OpenSSL embeds CFLAGS in the library.
        unset CFLAGS
        perl ../../openssl/Configure "$crypto" no-shared no-tests no-module no-dso no-apps \
            no-autoload-config no-filenames -O3 -fno-common "$flag$oldest"
        make -j"$jobs" build_generated
        make -j"$jobs" libcrypto.a
    )
    cmake_build() {
        src=$1 dir=$2
        shift 2
        cmake -S "$work/$src" -B "$dir" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
            "-DCMAKE_C_FLAGS=-fno-common -ffile-prefix-map=\"$work\"=." -DCMAKE_SYSTEM_NAME="$system" \
            -DCMAKE_OSX_SYSROOT="$sysroot" -DCMAKE_OSX_ARCHITECTURES=arm64 \
            -DCMAKE_OSX_DEPLOYMENT_TARGET="$oldest" "$@"
        cmake --build "$dir" --parallel "$jobs"
    }
    cmake_build libexpat/expat expat -DEXPAT_BUILD_TESTS=OFF -DEXPAT_BUILD_TOOLS=OFF \
        -DEXPAT_BUILD_DOCS=OFF -DEXPAT_BUILD_EXAMPLES=OFF
    mkdir include
    cp "$work/libexpat/expat/lib/expat.h" "$work/libexpat/expat/lib/expat_external.h" include/
    cp -R "$work/openssl/include/openssl" include/
    cp openssl/include/openssl/*.h include/openssl/
    cmake_build core core -DOPENSSL_INCLUDE_DIR="$PWD/include" \
        -DOPENSSL_CRYPTO_LIBRARY="$PWD/openssl/libcrypto.a" \
        -DEXPAT_INCLUDE_DIR="$PWD/include" -DEXPAT_LIBRARY="$PWD/expat/libexpat.a"
    cmake_build opus opus -DOPUS_PACKAGE_VERSION="$opus_version"
    # One object, with only the exported functions visible. The linker can't
    # hide a variable C leaves tentative, so -fno-common allows none.
    xcrun --sdk "$sdk" ld -r -arch arm64 -platform_version "$platform" "$oldest" \
        "$(xcrun --sdk "$sdk" --show-sdk-version)" -syslibroot "$sysroot" \
        -exported_symbols_list "$work/exports" -force_load core/libmoonlight-common-c.a \
        -u _opus_multistream_decode -u _opus_multistream_decoder_create \
        -u _opus_multistream_decoder_destroy -u _opus_strerror \
        core/enet/libenet.a expat/libexpat.a opus/libopus.a openssl/libcrypto.a \
        -o GameStreamCore.o
    xcrun --sdk "$sdk" libtool -static -o libGameStreamCore.a GameStreamCore.o
)
build ios iphoneos iOS ios64-xcrun ios 18.0 -miphoneos-version-min=
build simulator iphonesimulator iOS iossimulator-arm64-xcrun ios-simulator 18.0 -mios-simulator-version-min=
build mac macosx Darwin darwin64-arm64-cc macos 14.0 -mmacosx-version-min=

rm -rf "$framework"
xcodebuild -create-xcframework \
    -library ios/libGameStreamCore.a -headers headers \
    -library simulator/libGameStreamCore.a -headers headers \
    -library mac/libGameStreamCore.a -headers headers \
    -output "$framework"

# The licences the app must show, as they come with each source.
rm -rf "$out/licenses"
mkdir "$out/licenses"
cp core/LICENSE.txt "$out/licenses/moonlight-common-c.txt"
cp core/enet/LICENSE "$out/licenses/enet.txt"
cp core/nanors/LICENSE "$out/licenses/nanors.txt"
cp opus/COPYING "$out/licenses/opus.txt"
cp opus/LICENSE_PLEASE_READ.txt "$out/licenses/opus-patents.txt"
cp libexpat/expat/COPYING "$out/licenses/expat.txt"
cp openssl/LICENSE.txt "$out/licenses/openssl.txt"
echo "$stamp" > "$out/ready"
echo "Built $framework" >&3
