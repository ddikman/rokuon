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
# build, the archive and the export all go to build/release (the build's derived data too, so the shared derived data in
# ~/Library/Developer/Xcode is left alone), and the finished zip to dist/; both folders are git-ignored. A zip that is
# already in dist/ is never replaced. The script never commits, tags or pushes.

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
derived_data=$release_dir/DerivedData
archive=$release_dir/Rokuon.xcarchive
export_dir=$release_dir/export
export_options=$release_dir/ExportOptions.plist
app=$export_dir/Rokuon.app
notarize_zip=$release_dir/Rokuon-notarize.zip
notarize_log=$release_dir/notarytool-submit.log
dist_dir=dist
# The finished zip is made here and then moved to final_zip, so that nothing is ever written over a file in dist/.
release_zip=$release_dir/Rokuon-$version.zip
final_zip=$dist_dir/Rokuon-$version.zip

# --- Checks, in this order: tools, clean tree, signing setup ----------------------------------------------------------

check_tools() {
    step "Checking that the tools are installed"
    local tool
    for tool in git xcrun ditto codesign spctl shasum link; do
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

# The value of the last active assignment of the build setting $1 in $local_config. That is the one Xcode uses: a later
# line beats an earlier one, a line that starts with // is a comment, and so is everything after a // on a line. The
# result is empty when the setting is never assigned, or when its last assignment is empty. A conditional assignment
# such as KEY[sdk=macosx*] is a different setting and is not read.
last_assignment() {
    sed -n -e 's://.*$::' -e "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$local_config" |
        sed 's/[[:space:]]*$//' |
        tail -n 1
}

check_signing_setup() {
    step "Checking $local_config"
    [[ -f $local_config ]] || fail "$local_config is missing, so copy $local_config.example to it and fill in your team (see docs/releasing.md)."

    local style identity team
    style=$(last_assignment CODE_SIGN_STYLE)
    identity=$(last_assignment CODE_SIGN_IDENTITY)
    team=$(last_assignment DEVELOPMENT_TEAM)

    if [[ $style != Manual ]]; then
        fail "$local_config must set CODE_SIGN_STYLE = Manual, which Developer ID signing needs (the last assignment counts)."
    fi
    if [[ $identity != "Developer ID Application" && $identity != "Developer ID Application:"* ]]; then
        fail "$local_config must set CODE_SIGN_IDENTITY = Developer ID Application, not a development identity (the last assignment counts)."
    fi
    # An Apple Developer team id is ten capital letters and digits.
    local team_pattern='^[A-Z0-9]{10}$'
    if [[ ! $team =~ $team_pattern ]]; then
        fail "$local_config must set DEVELOPMENT_TEAM to your Apple Developer team id, ten capital letters and digits (the last assignment counts)."
    fi
    if [[ $team == ABCDE12345 ]]; then
        fail "DEVELOPMENT_TEAM in $local_config is still the placeholder from the example, so set it to your own team id."
    fi
}

check_output_free() {
    step "Checking that $final_zip does not exist yet"
    # -L as well as -e: -e is false for a link that points nowhere, and a zip written through such a link would create
    # the file the link points to.
    if [[ -e $final_zip || -L $final_zip ]]; then
        fail "$final_zip already exists, so move it away or release another version."
    fi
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
        -derivedDataPath "$derived_data" \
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
    # Whether notarytool exits with a failure status for a rejected app depends on the Xcode version, so the status it
    # prints says what Apple decided. The release only goes on when Apple accepted the app and notarytool itself also
    # exited with 0.
    local submit_status=0
    xcrun notarytool submit "$notarize_zip" --keychain-profile "$notary_profile" --wait | tee "$notarize_log" || submit_status=$?
    if grep -q 'status: Accepted' "$notarize_log"; then
        if [[ $submit_status -eq 0 ]]; then
            return
        fi
        fail "notarytool printed \"status: Accepted\" but stopped with exit status $submit_status, so the result is not trusted: read its message above, then run the script again."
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
    step "Zipping the app into $release_zip"
    ditto -c -k --keepParent "$app" "$release_zip"

    step "Moving the zip to $final_zip without replacing anything"
    # The check at the start was minutes ago, and ditto would replace a file that has appeared since. So the zip is made
    # in build/release, which this script owns, and link puts it in dist/ only if the name is still free: it fails for
    # a file, a folder and a link that points nowhere alike.
    link "$release_zip" "$final_zip" || fail "could not put the zip at $final_zip, and nothing was replaced, so read the reason above. The finished zip is still at $release_zip."
    rm "$release_zip"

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
