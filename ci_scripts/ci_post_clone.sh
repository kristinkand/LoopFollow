#!/bin/sh
# Xcode Cloud runs this right after it clones the repository (ci_scripts/ci_post_clone.sh).
#
# The GitHub build hands the team ID to Fastlane as the TEAMID secret. Xcode Cloud doesn't use Fastlane, so the team
# ID comes from the workflow's environment variable TEAM_ID (App Store Connect > Xcode Cloud > Manage Workflows >
# Environment) and goes into LoopFollowConfigOverride.xcconfig, which Config.xcconfig includes and git ignores;
# nothing with the team ID is committed.
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ -z "$TEAM_ID" ]; then
    echo "error: set the environment variable TEAM_ID in this Xcode Cloud workflow to your Apple Developer team ID"
    exit 1
fi
# the targets take their team from LF_DEVELOPMENT_TEAM (DEVELOPMENT_TEAM = $(LF_DEVELOPMENT_TEAM) in the project),
# and Config.xcconfig's unique_id, which names the bundle identifiers, from DEVELOPMENT_TEAM
{
    echo "LF_DEVELOPMENT_TEAM = $TEAM_ID"
    echo "DEVELOPMENT_TEAM = $TEAM_ID"
    # the two extensions' Info.plists read MARKETING_VERSION, which the project never sets; a GitHub build's export
    # fills their version in from the app, Xcode Cloud's doesn't, and App Store Connect refuses the upload (ITMS-90057)
    echo 'MARKETING_VERSION = $(LOOP_FOLLOW_MARKETING_VERSION)'
} > LoopFollowConfigOverride.xcconfig
echo "Xcode Cloud: LoopFollowConfigOverride.xcconfig written with the workflow's team ID"

# LoopFollow doesn't commit Package.resolved (.gitignore), but Xcode Cloud only builds with one (it turns automatic
# package resolution off). Resolving once here writes LoopFollow.xcworkspace/xcshareddata/swiftpm/Package.resolved,
# with the newest versions the project allows, as a GitHub build would use.
xcodebuild -resolvePackageDependencies -workspace LoopFollow.xcworkspace -scheme LoopFollow
ls -l LoopFollow.xcworkspace/xcshareddata/swiftpm/Package.resolved
