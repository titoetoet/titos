# deploy/target.sh – the Kindle build target, sourced by the build and dist scripts ($ROOT set).
# shellcheck shell=sh disable=SC2034  # sourced: the variables are used by the scripts that source it
#
# Hard-float firmware (default; >= 5.16.3: Oasis 3 on 5.18.2, Paperwhite 12 on 5.20.2):
# arm-unknown-linux-gnueabihf, Plato's prebuilt armhf libraries in libs/ (apps/home/build.sh
# downloads them).
#
# Kindle Oasis 2 (MISE_ENV=koa2, mise.koa2.toml): FW 5.16.2.1.1 is its last firmware and it is
# soft-float (/lib/ld-linux.so.3): KINDLE_TARGET=armv7-unknown-linux-gnueabi, the FPU still used
# through .cargo/config.toml ("softfp"), FreeType and HarfBuzz built by
# deploy/build-softfloat-libs.sh (libs-softfloat/).
KINDLE_GLIBC=${KINDLE_GLIBC:-2.19}
KINDLE_TARGET=${KINDLE_TARGET:-arm-unknown-linux-gnueabihf}
case $KINDLE_TARGET in
	*gnueabihf)
		KINDLE_LIBS_DIR=$ROOT/libs
		KINDLE_LIBS="libz.so.1 libbz2.so.1.0 libpng16.so.16 libfreetype.so.6 libharfbuzz.so.0" ;;
	*)
		KINDLE_LIBS_DIR=$ROOT/libs-softfloat
		KINDLE_LIBS="libfreetype.so.6 libharfbuzz.so.0" ;;
esac

# Makes sure the C libraries of the target are there.
kindle_libs() {
	[ -e "$KINDLE_LIBS_DIR/libharfbuzz.so" ] && return 0
	case $KINDLE_TARGET in
		*gnueabihf) "$ROOT/apps/home/build.sh" --libs-only ;;
		*) KINDLE_GLIBC=$KINDLE_GLIBC "$ROOT/deploy/build-softfloat-libs.sh" ;;
	esac
}
