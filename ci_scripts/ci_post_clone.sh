#!/bin/sh
# Xcode Cloud runs this right after it clones the repository (ci_scripts/ci_post_clone.sh).
#
# The GitHub build hands the team ID to Fastlane as the TEAMID secret. Xcode Cloud doesn't use Fastlane: it gives
# every script the team ID as CI_TEAM_ID, so nothing has to be set by hand. The ID goes into
# LoopFollowConfigOverride.xcconfig, which Config.xcconfig includes and git ignores; nothing with the team ID is
# committed.
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ -z "$CI_TEAM_ID" ]; then
    echo "error: no team ID: Xcode Cloud gave no CI_TEAM_ID"
    exit 1
fi
# the targets take their team from LF_DEVELOPMENT_TEAM (DEVELOPMENT_TEAM = $(LF_DEVELOPMENT_TEAM) in the project),
# and Config.xcconfig's unique_id, which names the bundle identifiers, from DEVELOPMENT_TEAM
{
    echo "LF_DEVELOPMENT_TEAM = $CI_TEAM_ID"
    echo "DEVELOPMENT_TEAM = $CI_TEAM_ID"
} > LoopFollowConfigOverride.xcconfig
echo "Xcode Cloud: LoopFollowConfigOverride.xcconfig written with the team ID"

# Xcode Cloud may check out the commit without its branch. The app reads its branch from git
# (capture-build-details.sh), so a detached checkout would show no branch. Put the branch back.
if [ -n "$CI_BRANCH" ]; then
    git checkout -B "$CI_BRANCH"
    echo "Xcode Cloud: on branch $CI_BRANCH"
fi

# Xcode Cloud doesn't resolve Swift packages itself (it turns automatic package resolution off, for this script too),
# so it builds with the committed LoopFollow.xcworkspace/xcshareddata/swiftpm/Package.resolved. When a package is
# added or updated, resolve in Xcode and commit that file with it.
if [ ! -f LoopFollow.xcworkspace/xcshareddata/swiftpm/Package.resolved ]; then
    echo "error: LoopFollow.xcworkspace/xcshareddata/swiftpm/Package.resolved is missing; Xcode Cloud needs it"
    exit 1
fi
