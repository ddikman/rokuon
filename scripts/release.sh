#!/usr/bin/env bash
#
# Builds Rokuon, signs it with a Developer ID certificate, has Apple notarise it, and zips it for download.
#
#     scripts/release.sh <version>        for example: scripts/release.sh 0.1.0
#
# Optional environment:
#     BUILD_NUMBER    the build number (CFBundleVersion), a whole number; default 1
#     NOTARY_PROFILE  the notarytool keychain profile to submit with; default rokuon-notary
#
# The one-time setup (a Developer ID certificate, App/Config/Local.xcconfig, notarytool credentials) and the release
# steps are in docs/releasing.md. The signing, export, notarisation and stapling steps below have not been run yet.
#
# The version goes to xcodebuild on the command line, so no tracked file changes and the working tree stays clean. The
# archive and the export go to build/release, and the finished zip to dist/; both folders are git-ignored. The script
# never commits, tags or pushes.

set -euo pipefail
# So that the error trap below also fires for a command that fails inside one of the functions.
set -o errtrace

usage() {
    cat <<'USAGE'
Usage: scripts/release.sh <version>

  <version>  the version to release, written like 1.2.3

Environment:
  BUILD_NUMBER    the build number (CFBundleVersion), a whole number; default 1
  NOTARY_PROFILE  the notarytool keychain profile to submit with; default rokuon-notary
USAGE
}

current_step="starting"

step() {
    current_step=$*
    printf '\n==> %s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

# Any command that fails after this point stops the release and names the step it happened in.
trap 'printf "\nerror: the step \"%s\" failed, so the release stopped. Nothing was committed, tagged or pushed.\n" "$current_step" >&2' ERR

# --- Arguments --------------------------------------------------------------------------------------------------------

case ${1:-} in
-h | --help)
    usage
    exit 0
    ;;
esac

if [[ $# -ne 1 ]]; then
    usage >&2
    exit 2
fi

version=$1
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+$'
if [[ ! $version =~ $version_pattern ]]; then
    printf 'error: "%s" is not a version number like 1.2.3.\n\n' "$version" >&2
    usage >&2
    exit 2
fi

build_number=${BUILD_NUMBER:-1}
build_pattern='^[0-9]+$'
if [[ ! $build_number =~ $build_pattern ]]; then
    fail "BUILD_NUMBER must be a whole number such as 2, not \"$build_number\"."
fi

notary_profile=${NOTARY_PROFILE:-rokuon-notary}

# --- Where things are -------------------------------------------------------------------------------------------------

# The repository root is the folder above this script's, wherever the script is run from.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

local_config=App/Config/Local.xcconfig
release_dir=build/release
archive=$release_dir/Rokuon.xcarchive
export_dir=$release_dir/export
export_options=$release_dir/ExportOptions.plist
app=$export_dir/Rokuon.app
notarize_zip=$release_dir/Rokuon-notarize.zip
notarize_log=$release_dir/notarytool-submit.log
dist_dir=dist
final_zip=$dist_dir/Rokuon-$version.zip

# --- Checks, in this order: tools, clean tree, signing setup ----------------------------------------------------------

check_tools() {
    step "Checking that the tools are installed"
    local tool
    for tool in git xcrun ditto codesign spctl shasum; do
        command -v "$tool" >/dev/null 2>&1 || fail "$tool was not found, so run this on a Mac with the Xcode command line tools installed."
    done
    # xcodebuild and the notary tools live inside Xcode itself, so ask xcrun for them.
    for tool in xcodebuild notarytool stapler; do
        xcrun --find "$tool" >/dev/null 2>&1 || fail "xcrun cannot find $tool, so install Xcode and select it with xcode-select."
    done
}

check_clean_tree() {
    step "Checking that the working tree is clean"
    local changes
    changes=$(git status --porcelain) || fail "git could not read the working tree, so run this from a clone of the repository."
    if [[ -n $changes ]]; then
        fail "the working tree has uncommitted changes, so commit or stash them first: a release must be built from a commit."
    fi
}

check_signing_setup() {
    step "Checking $local_config"
    [[ -f $local_config ]] || fail "$local_config is missing, so copy $local_config.example to it and fill in your team (see docs/releasing.md)."

    # Lines that start with // are comments, so only an assignment at the start of a line counts.
    if ! grep -Eq '^[[:space:]]*CODE_SIGN_STYLE[[:space:]]*=[[:space:]]*Manual([[:space:]]|$)' "$local_config"; then
        fail "$local_config must set CODE_SIGN_STYLE = Manual, which Developer ID signing needs."
    fi
    if ! grep -Eq '^[[:space:]]*CODE_SIGN_IDENTITY[[:space:]]*=[[:space:]]*Developer ID Application' "$local_config"; then
        fail "$local_config must set CODE_SIGN_IDENTITY = Developer ID Application, not a development identity."
    fi
    local team
    team=$(sed -n 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*\([A-Za-z0-9]*\).*$/\1/p' "$local_config" | tail -n 1)
    if [[ -z $team ]]; then
        fail "$local_config must set DEVELOPMENT_TEAM to your Apple Developer team id."
    fi
    if [[ $team == ABCDE12345 ]]; then
        fail "DEVELOPMENT_TEAM in $local_config is still the placeholder from the example, so set it to your own team id."
    fi
}

check_output_free() {
    step "Checking that $final_zip does not exist yet"
    [[ ! -e $final_zip ]] || fail "$final_zip already exists, so move it away or release another version."
}

# --- The release ------------------------------------------------------------------------------------------------------

prepare() {
    step "Preparing $release_dir and $dist_dir"
    rm -rf "$release_dir"
    mkdir -p "$release_dir" "$dist_dir"
}

archive_app() {
    step "Archiving Rokuon $version (build $build_number), Release configuration, for Intel and Apple silicon"
    xcodebuild archive \
        -project App/Rokuon.xcodeproj \
        -scheme Rokuon \
        -configuration Release \
        -destination 'generic/platform=macOS' \
        -archivePath "$archive" \
        MARKETING_VERSION="$version" \
        CURRENT_PROJECT_VERSION="$build_number"
}

export_app() {
    step "Exporting the archive, signed with Developer ID"
    # The team defaults to the one the archive was built with, which comes from Local.xcconfig.
    cat >"$export_options" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
</dict>
</plist>
PLIST
    xcodebuild -exportArchive \
        -archivePath "$archive" \
        -exportPath "$export_dir" \
        -exportOptionsPlist "$export_options"
    [[ -d $app ]] || fail "the export did not produce $app."
}

notarise_app() {
    step "Zipping the app to send to Apple"
    ditto -c -k --keepParent "$app" "$notarize_zip"

    step "Submitting to Apple's notary service with the keychain profile $notary_profile (this can take several minutes)"
    # Whether notarytool exits with a failure status for a rejected app depends on the Xcode version, so the output it
    # prints decides the outcome and the exit status only goes into the message.
    local submit_status=0
    xcrun notarytool submit "$notarize_zip" --keychain-profile "$notary_profile" --wait | tee "$notarize_log" || submit_status=$?
    if grep -q 'status: Accepted' "$notarize_log"; then
        return
    fi
    if grep -q '^[[:space:]]*status:' "$notarize_log"; then
        local submission_id
        submission_id=$(awk '/^[[:space:]]*id:/ { print $2; exit }' "$notarize_log")
        fail "Apple did not accept the app, so see why with: xcrun notarytool log ${submission_id:-<submission id>} --keychain-profile $notary_profile"
    fi
    fail "notarytool stopped with exit status $submit_status before Apple gave a result, so read its message above (see docs/releasing.md)."
}

staple_app() {
    step "Stapling the notarisation ticket to the app"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
}

verify_app() {
    step "Checking the app with Gatekeeper (spctl)"
    spctl -a -vv "$app"

    step "Checking the code signature (codesign)"
    codesign --verify --deep --strict --verbose=2 "$app"
}

package_app() {
    step "Zipping the app into $final_zip"
    ditto -c -k --keepParent "$app" "$final_zip"

    step "SHA-256 of $final_zip"
    shasum -a 256 "$final_zip"
}

check_tools
check_clean_tree
check_signing_setup
check_output_free
prepare
archive_app
export_app
notarise_app
staple_app
verify_app
package_app

printf '\nDone: %s\nNothing was committed, tagged or pushed. Try the zip on another Mac, then tag and publish it yourself (docs/releasing.md).\n' "$final_zip"
